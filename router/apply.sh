#!/bin/sh
# Runs ON THE ROUTER. Installs the rendered files from the directory this
# script lives in, with a backup and an automatic rollback.
#
#   sh apply.sh            install, arm a 300 s rollback, reload everything
#   sh apply.sh keep       cancel the pending rollback (keep the new config)
#   sh apply.sh rollback   restore the last backup immediately
#
#   ROLLBACK_SECS=900 sh apply.sh    longer rollback timer
#
# Order of a normal run: preflight -> backup -> arm rollback -> install -> activate.
# If the router becomes unreachable, the rollback restores the backup by itself.
set -e

SRC=$(cd "$(dirname "$0")" && pwd)            # where the rendered files are
STATE=/tmp/dmz-isolation                       # rollback pid, last backup (RAM, gone after reboot)
CFGS="network firewall dropbear uhttpd dhcp"   # /etc/config files that get backed up
ROLLBACK_SECS=${ROLLBACK_SECS:-300}
HOTPLUG=/etc/hotplug.d/iface/90-dmz-isolation

# Files render.sh produces; all must be there before anything is touched.
REQUIRED="network firewall vm-out.nft vm-in.nft pve-updates.nft vm6.nft dmz6-nd-in.nft dmz6-nd-out.nft
          90-dmz-isolation.conf services.uci ipv6.sh hotplug-iface"

restart_all() {
	service network reload
	sleep 5
	service firewall restart
	service dnsmasq restart
	service odhcpd restart
	service uhttpd restart
	service dropbear restart
}

# =============================================================================
# keep / rollback
# =============================================================================
keep() {
	[ -f $STATE/rollback.pid ] || { echo "no rollback pending"; exit 0; }
	pid=$(cat $STATE/rollback.pid)
	# the timer script and its "sleep" child
	kill "$pid" $(pgrep -P "$pid") 2>/dev/null || true
	rm -f $STATE/rollback.pid
	echo "rollback cancelled - new configuration kept"
}

rollback() {
	B=$(cat $STATE/last-backup 2>/dev/null) || { echo "no backup recorded"; exit 1; }
	sh "$B/restore.sh"
}

case "${1:-apply}" in
keep)     keep;     exit 0 ;;
rollback) rollback; exit 0 ;;
apply)    ;;
*)        echo "usage: $0 [apply|keep|rollback]"; exit 2 ;;
esac

# =============================================================================
# 1. Preflight: nothing is changed if any of this fails
# =============================================================================
pkg_installed() { apk info -e "$1" >/dev/null 2>&1 || opkg list-installed 2>/dev/null | grep -q "^$1 "; }
pkg_installed kmod-macvlan || { echo "error: package kmod-macvlan missing (apk add kmod-macvlan / opkg install kmod-macvlan)"; exit 1; }

for f in $REQUIRED; do
	[ -f "$SRC/$f" ] || { echo "error: $SRC/$f missing - run render.sh first"; exit 1; }
done
uci -c "$SRC" show network  >/dev/null || { echo "error: network does not parse";  exit 1; }
uci -c "$SRC" show firewall >/dev/null || { echo "error: firewall does not parse"; exit 1; }

# =============================================================================
# 2. Backup, with a restore.sh that puts everything back
# =============================================================================
mkdir -p $STATE
B=/root/dmz-isolation-backup-$(date +%Y%m%d-%H%M%S)
mkdir -p "$B"
for f in $CFGS; do cp /etc/config/$f "$B/"; done
[ -d /etc/dmz-isolation ]                 && cp -a /etc/dmz-isolation "$B/dmz-isolation"
[ -f /etc/sysctl.d/90-dmz-isolation.conf ] && cp /etc/sysctl.d/90-dmz-isolation.conf "$B/"
[ -f $HOTPLUG ]                           && cp $HOTPLUG "$B/hotplug-iface"

# Paths are filled in now; \$f stays a variable inside restore.sh.
cat > "$B/restore.sh" <<EOF
#!/bin/sh
# Restores the state from before apply.sh ran, from $B

# Stop the IPv6 hook and remove what ipv6.sh installed (proxy NDP, routes)
rm -f $HOTPLUG
[ -x /etc/dmz-isolation/ipv6.sh ] && /etc/dmz-isolation/ipv6.sh clear

# Put the files back
for f in $CFGS; do cp $B/\$f /etc/config/\$f; done
rm -rf /etc/dmz-isolation
[ -d $B/dmz-isolation ] && cp -a $B/dmz-isolation /etc/dmz-isolation
rm -f /etc/sysctl.d/90-dmz-isolation.conf
[ -f $B/90-dmz-isolation.conf ] && cp $B/90-dmz-isolation.conf /etc/sysctl.d/
[ -f $B/hotplug-iface ] && cp $B/hotplug-iface $HOTPLUG

# Activate
sysctl -w net.ipv4.conf.all.arp_announce=0 >/dev/null
service network reload
sleep 5
service firewall restart
service dnsmasq restart
service odhcpd restart
service uhttpd restart
service dropbear restart
[ -x /etc/dmz-isolation/ipv6.sh ] && /etc/dmz-isolation/ipv6.sh

logger -t dmz-isolation "restored $B"
echo "restored $B"
EOF
echo "$B" > $STATE/last-backup
echo "backup:   $B"

# =============================================================================
# 3. Arm the rollback timer: restores the backup unless "apply.sh keep" runs first
# =============================================================================
cat > $STATE/rollback.sh <<EOF
#!/bin/sh
sleep $ROLLBACK_SECS
sh $B/restore.sh
rm -f $STATE/rollback.pid
EOF
chmod +x $STATE/rollback.sh
start-stop-daemon -S -b -m -p $STATE/rollback.pid -x $STATE/rollback.sh
echo "rollback: armed, restores in ${ROLLBACK_SECS}s unless you run: sh /etc/dmz-isolation/apply.sh keep"

# =============================================================================
# 4. Install
# =============================================================================
# network: the rendered file, plus what the templates don't manage, taken from
# the config just backed up: the globals section (DUID, ULA prefix, packet
# steering) and lan's DHCP client identity (the home router's fixed lease for
# the router depends on it).
cp "$SRC/network" /etc/config/network
uci -q -c "$B" show network.globals | sed -n 's/^network\.globals/set network.globals/p' | uci -q batch
for o in sendclientid clientid hostname multipath; do
	v=$(uci -q -c "$B" get network.lan.$o) && uci set network.lan.$o="$v"
done
uci commit network

# firewall and its nft includes
cp "$SRC/firewall" /etc/config/firewall
mkdir -p /etc/dmz-isolation
cp "$SRC/vm-out.nft" "$SRC/vm-in.nft" "$SRC/pve-updates.nft" /etc/dmz-isolation/
cp "$SRC/dmz6-nd-in.nft" "$SRC/dmz6-nd-out.nft" /etc/dmz-isolation/
# vm6.nft belongs to ipv6.sh: start from the placeholder (nothing passes) until it runs
cp "$SRC/vm6.nft" /etc/dmz-isolation/vm6.nft

# scripts, IPv6 hook, sysctl
cp "$SRC/check.sh" "$SRC/watch-dmz.sh" "$SRC/apply.sh" "$SRC/ipv6.sh" /etc/dmz-isolation/
chmod +x /etc/dmz-isolation/*.sh
cp "$SRC/hotplug-iface" $HOTPLUG
cp "$SRC/90-dmz-isolation.conf" /etc/sysctl.d/

# dropbear, uhttpd, dhcp: changed in place by services.uci. The odhcpd sections
# for the dmz are recreated from scratch (or stay gone with IPv6 off).
uci -q delete dhcp.dmz || true
uci -q delete dhcp.dmz_uplink || true
uci -q batch < "$SRC/services.uci" || true
# IPv6: odhcpd relays the router advertisements to the VM, also after a reboot
uci -q get dhcp.dmz >/dev/null && /etc/init.d/odhcpd enable

# =============================================================================
# 5. Activate
# =============================================================================
sysctl -p /etc/sysctl.d/90-dmz-isolation.conf
fw4 check
restart_all
# the hotplug hook runs ipv6.sh too, but don't depend on its timing
sleep 3
/etc/dmz-isolation/ipv6.sh || echo "warning: ipv6.sh failed - see: logread -e dmz-isolation"

echo
echo "APPLIED. Now run: sh /etc/dmz-isolation/check.sh"
echo "Keep it with:     sh /etc/dmz-isolation/apply.sh keep   (otherwise it rolls back in ${ROLLBACK_SECS}s)"
