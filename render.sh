#!/usr/bin/env bash
# Render the router configuration from config.env into out/router/.
# Usage: ./render.sh [config.env]
#
#   1. load config.env
#   2. check the values
#   3. compute derived values
#   4. fill in the templates (templates/openwrt/, router/*.tpl)
#   5. add the optional parts (IPv6, port forwards)
#   6. print a summary
#
# Templates use ${NAME} placeholders. Only the names in TEMPLATE_VARS are
# replaced, so nftables/uci syntax like @dnsmasq[0] passes through untouched.
set -euo pipefail
cd "$(dirname "$0")"

TPL=templates/openwrt
OUT=out/router

die()  { echo "error: $*" >&2; exit 1; }
warn() { echo "warning: $*" >&2; }

# =============================================================================
# 1. Load config.env
# =============================================================================
CONF="${1:-config.env}"
[ -f "$CONF" ] || die "$CONF not found (cp config.env.example config.env)"
# shellcheck disable=SC1090
case "$CONF" in /*) . "$CONF" ;; *) . "./$CONF" ;; esac

# Old names from before the rename to HOME_ROUTER_* still work.
for suffix in IP MAC LL6; do
  old=FRITZ_$suffix new=HOME_ROUTER_$suffix
  if [ -n "${!old:-}" ] && [ -z "${!new:-}" ]; then
    printf -v "$new" '%s' "${!old}"
    warn "$old in $CONF is deprecated, rename it to $new"
  fi
done

# Defaults for the optional settings
ENABLE_IPV6="${ENABLE_IPV6:-0}"
VM_IP6_IID="${VM_IP6_IID:-::fa}"
HOME_PREFIX6_LEN="${HOME_PREFIX6_LEN:-56}"
HOME_ROUTER_LL6="${HOME_ROUTER_LL6:-}"
FWD_TCP_PORTS="${FWD_TCP_PORTS:-}"
FWD_UDP_PORTS="${FWD_UDP_PORTS:-}"
ENABLE_PVE_UI_FORWARD="${ENABLE_PVE_UI_FORWARD:-0}"
ENABLE_PVE_SSH_FORWARD="${ENABLE_PVE_SSH_FORWARD:-0}"
ENABLE_VM_SSH_FORWARD="${ENABLE_VM_SSH_FORWARD:-0}"

# =============================================================================
# 2. Check the values
# =============================================================================
is_ip()    { [[ $1 =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; }
is_mac()   { [[ ${1,,} =~ ^([0-9a-f]{2}:){5}[0-9a-f]{2}$ ]]; }
is_ports() { [[ -z $1 || $1 =~ ^[0-9]+([[:space:]]*,[[:space:]]*[0-9]+)*$ ]]; }
is_0_or_1() { [[ $1 == [01] ]]; }

# need VAR...: each must be set and not empty
need() {
  local v
  for v in "$@"; do [ -n "${!v:-}" ] || die "$v is empty in $CONF"; done
}

need ROUTER_SSH LAN_NET HOME_ROUTER_IP HOME_ROUTER_MAC \
     ROUTER_UP_DEV ROUTER_DOWN_DEV ROUTER_LAN_IP \
     VM_IP VM_MAC VM_VLAN VM_MACVLAN_MAC \
     MGMT_ROUTER_IP MGMT_HOST_IP MGMT_NETMASK \
     PVE_UPDATE_PORTS ROUTE_TABLE MACVLAN_DEV

for v in HOME_ROUTER_IP ROUTER_LAN_IP VM_IP MGMT_ROUTER_IP MGMT_HOST_IP MGMT_NETMASK; do
  is_ip "${!v}" || die "$v='${!v}' is not an IPv4 address"
done
[[ $LAN_NET =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}/[0-9]{1,2}$ ]] || die "LAN_NET must look like 192.168.178.0/24"

for v in HOME_ROUTER_MAC VM_MAC VM_MACVLAN_MAC; do
  is_mac "${!v}" || die "$v='${!v}' is not a MAC address"
done
if [[ ${HOME_ROUTER_MAC,,} == aa:bb:cc:dd:ee:01 || ${VM_MAC,,} == bc:24:11:00:00:01 ]]; then
  die "HOME_ROUTER_MAC / VM_MAC still have the example values - fill in your real MACs"
fi
# The macvlan's MAC is made up, so it must be a locally administered unicast MAC:
# bit 1 of the first byte set, bit 0 clear.
first_byte=$(( 0x${VM_MACVLAN_MAC:0:2} ))
(( first_byte & 2 )) || die "VM_MACVLAN_MAC must be locally administered (first byte 02, 06, 0a, ...)"
(( first_byte & 1 )) && die "VM_MACVLAN_MAC must not be a multicast MAC (first byte must be even)"

[[ $VM_VLAN =~ ^[0-9]+$ ]] && (( VM_VLAN >= 2 && VM_VLAN <= 4094 )) || die "VM_VLAN must be 2..4094"
[ "$ROUTER_UP_DEV" != "$ROUTER_DOWN_DEV" ] || die "ROUTER_UP_DEV and ROUTER_DOWN_DEV must differ"

for v in FWD_TCP_PORTS FWD_UDP_PORTS PVE_UPDATE_PORTS; do
  is_ports "${!v}" || die "$v='${!v}' must be a comma-separated port list"
done

for v in ENABLE_IPV6 ENABLE_PVE_UI_FORWARD ENABLE_PVE_SSH_FORWARD ENABLE_VM_SSH_FORWARD; do
  is_0_or_1 "${!v}" || die "$v must be 0 or 1"
done
[ "$ENABLE_PVE_UI_FORWARD"  = 1 ] && need PVE_UI_PORT
[ "$ENABLE_PVE_SSH_FORWARD" = 1 ] && need PVE_SSH_PORT
[ "$ENABLE_VM_SSH_FORWARD"  = 1 ] && need VM_SSH_PORT

# IPv6 values are checked even with IPv6 off, so a typo shows up right away.
VM_IP6_IID="${VM_IP6_IID,,}"
if ! [[ $VM_IP6_IID =~ ^::([0-9a-f]{1,4}:){0,3}[0-9a-f]{1,4}$ ]] || [[ $VM_IP6_IID =~ ^::0+$ ]]; then
  die "VM_IP6_IID='$VM_IP6_IID' must be an interface ID like ::fa or ::1:2:3:4"
fi
[[ $HOME_PREFIX6_LEN =~ ^[0-9]+$ ]] && (( HOME_PREFIX6_LEN >= 32 && HOME_PREFIX6_LEN <= 64 )) || \
  die "HOME_PREFIX6_LEN must be 32..64 (what your home router shows as its IPv6 prefix, e.g. 56)"

# =============================================================================
# 3. Compute derived values
# =============================================================================
# The VM's VLAN device on the router, e.g. eth1.100
VM_DEV="${ROUTER_DOWN_DEV}.${VM_VLAN}"

# Home router's link-local address. Unless set, derive it from its MAC the way
# most routers form it (EUI-64): flip bit 1 of the first byte, put ff:fe in the middle.
#   aa:bb:cc:dd:ee:01 -> fe80::a8bb:ccff:fedd:ee01
if [ -z "$HOME_ROUTER_LL6" ]; then
  IFS=: read -r m1 m2 m3 m4 m5 m6 <<< "${HOME_ROUTER_MAC,,}"
  HOME_ROUTER_LL6=$(printf 'fe80::%x:%x:%x:%x' \
    $(( (0x$m1 ^ 2) << 8 | 0x$m2 )) $(( 0x$m3 << 8 | 0xff )) \
    $(( 0xfe << 8 | 0x$m4 ))        $(( 0x$m5 << 8 | 0x$m6 )))
fi
HOME_ROUTER_LL6="${HOME_ROUTER_LL6,,}"
[[ $HOME_ROUTER_LL6 =~ ^fe80::[0-9a-f:]+$ ]] || \
  die "HOME_ROUTER_LL6='$HOME_ROUTER_LL6' must be a link-local address (fe80::...)"

# IPv6 on the VM-side devices: only with ENABLE_IPV6=1 (used in network.tpl)
VM_SIDE_IPV6="$ENABLE_IPV6"
# With IPv6, lan6 joins the home router's firewall zone (used in firewall.tpl)
HOME_ROUTER_ZONE_LAN6=""
[ "$ENABLE_IPV6" = 1 ] && HOME_ROUTER_ZONE_LAN6=$'\tlist network \'lan6\''

# Private and special IPv4 ranges: the VM may never reach these.
NONPUB="{ 0.0.0.0/8, 10.0.0.0/8, 100.64.0.0/10, 127.0.0.0/8, 169.254.0.0/16, 172.16.0.0/12, 192.0.0.0/24, 192.168.0.0/16, 198.18.0.0/15, 224.0.0.0/3 }"
# Inside 2000::/3, but never a real destination: Teredo, benchmarking, documentation, 6to4
NONPUB6="2001::/32, 2001:2::/48, 2001:db8::/32, 2002::/16"

# =============================================================================
# 4. Fill in the templates
# =============================================================================
TEMPLATE_VARS=(
  LAN_NET HOME_ROUTER_IP HOME_ROUTER_MAC HOME_ROUTER_LL6 HOME_ROUTER_ZONE_LAN6
  ROUTER_UP_DEV ROUTER_DOWN_DEV ROUTER_LAN_IP ROUTE_TABLE MACVLAN_DEV
  VM_IP VM_MAC VM_VLAN VM_MACVLAN_MAC VM_DEV VM_SIDE_IPV6
  MGMT_ROUTER_IP MGMT_HOST_IP MGMT_NETMASK PVE_UPDATE_PORTS
  FWD_TCP_PORTS FWD_UDP_PORTS NONPUB NONPUB6
  ENABLE_IPV6 VM_IP6_IID HOME_PREFIX6_LEN
  PVE_UI_PORT PVE_SSH_PORT VM_SSH_PORT
)
for v in "${TEMPLATE_VARS[@]}"; do export "$v=${!v:-}"; done
ENVSUBST_LIST=$(printf '${%s} ' "${TEMPLATE_VARS[@]}")

fill()   { envsubst "$ENVSUBST_LIST" < "$1"; }              # fill FILE  -> stdout
render() { fill "$TPL/$1" > "$OUT/$2"; }                    # render TEMPLATE OUTPUT
append() { { echo; fill "$TPL/$1"; } >> "$OUT/$2"; }        # append TEMPLATE OUTPUT, after a blank line

rm -rf out
mkdir -p "$OUT"

render network.tpl                network
render firewall.tpl               firewall
render vm-out.nft.tpl             vm-out.nft
render pve-updates.nft.tpl        pve-updates.nft
render 90-dmz-isolation.conf.tpl  90-dmz-isolation.conf
render vm6.nft.tpl                vm6.nft
render dmz6-nd-in.nft.tpl         dmz6-nd-in.nft
render dmz6-nd-out.nft.tpl        dmz6-nd-out.nft
render hotplug-iface.tpl          hotplug-iface
render services.uci.tpl           services.uci

# vm-in.nft: new connections to the VM, one rule per protocol with forwarded ports
{
  echo "# /etc/dmz-isolation/vm-in.nft  -> fw4 chain forward_dmz (traffic arriving on $MACVLAN_DEV)"
  echo "# New connections to the VM: only from public IPv4 sources, only these ports."
  echo "# Must match the FritzBox port forwards to $VM_IP."
  for proto in tcp udp; do
    ports=$FWD_TCP_PORTS; [ $proto = udp ] && ports=$FWD_UDP_PORTS
    [ -n "$ports" ] && echo "iifname \"$MACVLAN_DEV\" oifname \"$VM_DEV\" ip daddr $VM_IP ip saddr != $NONPUB $proto dport { $ports } counter accept comment \"vm-in $proto\""
  done
  [ -z "$FWD_TCP_PORTS$FWD_UDP_PORTS" ] && echo "# (no ports configured)"
  true
} > "$OUT/vm-in.nft"

# Scripts that run on the router, with the values filled in
cp router/apply.sh "$OUT/apply.sh"
fill router/check.sh.tpl     > "$OUT/check.sh"
fill router/watch-dmz.sh.tpl > "$OUT/watch-dmz.sh"
fill router/ipv6.sh.tpl      > "$OUT/ipv6.sh"
chmod +x "$OUT"/*.sh

# =============================================================================
# 5. Add the optional parts
# =============================================================================
if [ "$ENABLE_IPV6" = 1 ]; then
  append network-ipv6.tpl       network        # lan6, route and rule for the VM
  append firewall-ipv6.tpl      firewall       # includes for the IPv6 nft files
  # odhcpd relays the home router's RAs to the VM. RA only: no NDP relay (it would
  # proxy any address the VM claims), no DHCPv6. apply.sh deletes dhcp.dmz and
  # dhcp.dmz_uplink before this batch runs.
  fill "$TPL/services-ipv6.uci.tpl" >> "$OUT/services.uci"
fi
[ "$ENABLE_PVE_UI_FORWARD"  = 1 ] && append firewall-pve-ui.tpl  firewall
[ "$ENABLE_PVE_SSH_FORWARD" = 1 ] && append firewall-pve-ssh.tpl firewall
[ "$ENABLE_VM_SSH_FORWARD"  = 1 ] && append firewall-vm-ssh.tpl  firewall
echo commit >> "$OUT/services.uci"

# =============================================================================
# 6. Summary
# =============================================================================
echo "rendered into $OUT/:"
ls -1 "$OUT" | sed 's/^/  /'
echo
echo "VM side:   $VM_DEV (VLAN $VM_VLAN on $ROUTER_DOWN_DEV), VM $VM_IP / $VM_MAC"
echo "LAN side:  VM appears as $VM_IP behind $VM_MACVLAN_MAC"
if [ "$ENABLE_IPV6" = 1 ]; then
  echo "IPv6:      VM gets <LAN /64>$VM_IP6_IID via gateway $HOME_ROUTER_LL6, home /$HOME_PREFIX6_LEN blocked"
else
  echo "IPv6:      off (ENABLE_IPV6=0)"
fi
echo "Next:      ./deploy.sh   (or copy the files by hand, see the docs)"
