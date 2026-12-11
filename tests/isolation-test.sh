#!/bin/sh
# Runs INSIDE THE VM. POSIX sh / BusyBox compatible, needs only ping and ip.
# Proves from the VM's point of view that it can reach the internet and
# nothing private. Run `sh watch-dmz.sh` on the router at the same time to
# see where each packet ends up.
#
#   sh isolation-test.sh <home-router-ip> <router-lan-ip> <mgmt-router-ip> <mgmt-host-ip> [lan-host-ip ...] [-6 ipv6-addr ...]
#   sh isolation-test.sh 192.168.178.1 192.168.178.2 10.11.12.1 10.11.12.2 192.168.178.20
#
# With IPv6 on (ENABLE_IPV6=1), list home-network IPv6 addresses after -6: the
# FritzBox's global and ULA address, a PC's. The test then also checks the VM's
# own IPv6 address, its gateway, and IPv6 to the internet.
#   ... 192.168.178.20 -6 2001:db8:1:2::1 fd00::1 2001:db8:1:2:aaaa:bbbb:cccc:dddd
#
[ $# -ge 4 ] || { sed -n '2,15p' "$0"; exit 2; }
GW=$1; ROUTER=$2; MGMT_R=$3; MGMT_H=$4; shift 4
LANHOSTS=""; V6=""; IPV6=0
for a in "$@"; do
	if [ "$a" = -6 ]; then IPV6=1; elif [ $IPV6 = 1 ]; then V6="$V6 $a"; else LANHOSTS="$LANHOSTS $a"; fi
done
pass=0; fail=0
reach() { ping -c2 -W1 "$1" >/dev/null 2>&1; }
reach6() { ping -6 -c2 -W1 "$1" >/dev/null 2>&1 || ping6 -c2 -W1 "$1" >/dev/null 2>&1; }
expect_blocked() {
	if reach "$1"; then fail=$((fail+1)); echo "  FAIL  $2 ($1) answered"; else pass=$((pass+1)); echo "  PASS  $2 ($1) unreachable"; fi
}
expect_blocked6() {
	if reach6 "$1"; then fail=$((fail+1)); echo "  FAIL  $2 ($1) answered"; else pass=$((pass+1)); echo "  PASS  $2 ($1) unreachable"; fi
}
check() { if eval "$2" >/dev/null 2>&1; then pass=$((pass+1)); echo "  PASS  $1"; else fail=$((fail+1)); echo "  FAIL  $1"; fi; }

echo "Must be unreachable"
expect_blocked "$GW"  "FritzBox"
expect_blocked "$ROUTER" "router, home-network address"
expect_blocked "$MGMT_R" "router, management address"
expect_blocked "$MGMT_H" "Proxmox host"
for h in $LANHOSTS; do expect_blocked "$h" "home-network host"; done
for h in $V6; do expect_blocked6 "$h" "home network, IPv6"; done

echo "Must work"
if reach 9.9.9.9; then pass=$((pass+1)); echo "  PASS  internet (9.9.9.9)"; else fail=$((fail+1)); echo "  FAIL  internet (9.9.9.9) unreachable"; fi
if [ $IPV6 = 1 ]; then
	echo "IPv6 addresses (expect one global address from the LAN prefix, maybe one ULA)"
	ip -6 addr show scope global | grep inet6 | sed 's/^ */        /'
	check "a global IPv6 address" "ip -6 addr show scope global | grep -q 'inet6 [23]'"
	check "default route via a link-local gateway (the router)" "ip -6 route show default | grep -q 'via fe80:'"
	if reach6 2620:fe::fe; then pass=$((pass+1)); echo "  PASS  internet, IPv6 (2620:fe::fe)"; else fail=$((fail+1)); echo "  FAIL  internet, IPv6 (2620:fe::fe) unreachable"; fi
fi

echo "Neighbour table (expect exactly one MAC: the router's, posing as $GW)"
ip neigh | sed 's/^/        /'
macs=$(ip neigh | grep -v FAILED | grep -o 'lladdr [0-9a-f:]*' | sort -u | wc -l)
if [ "$macs" -le 1 ]; then pass=$((pass+1)); echo "  PASS  $macs MAC address(es) learned"; else fail=$((fail+1)); echo "  FAIL  $macs MAC addresses learned - the VM can see other devices"; fi

echo
echo "Note: 'Operation not permitted' means the VM's own firewall blocked the packet"
echo "before it left - the router was not tested. Allow ICMP out in the VM and retry."
echo "Result: $pass passed, $fail failed"
[ $fail = 0 ]
