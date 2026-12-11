#!/bin/sh
# Runs ON THE ROUTER. Read-only. Captures what the VM sends and what leaves
# towards the home router, so you can see where each packet ends up.
#
#   sh watch-dmz.sh [seconds]      default 120
#
# Run the isolation test inside the VM while this is running.

SECS=${1:-120}
TMP=/tmp/dmz-watch.$$

# The VM's IPv6 address, as installed by ipv6.sh (empty while IPv6 is off).
# (OLD= is the key older versions of ipv6.sh wrote.)
VM6=$(sed -n -e 's/^VM6=\([^ ]*\).*/\1/p' -e 's/^OLD=\([^ ]*\).*/\1/p' /var/run/dmz-isolation-ipv6.state 2>/dev/null)

# --- Capture filters ---------------------------------------------------------------
# TCP SYN over IPv6. pcap's tcp[...] only matches IPv4, so use fixed offsets in
# the IPv6 header instead: byte 6 = next header (6 = TCP), byte 40+13 = TCP flags
# (2 = SYN). Holds as long as there is no extension header, which is the normal case.
SYN6='(ip6[6] = 6 and ip6[53] & 2 != 0)'
SYN4='(tcp[tcpflags] & tcp-syn != 0)'

# VM side: everything the VM sends, and what the router answers
VM_FILTER="icmp or icmp6 or arp or $SYN4 or udp or $SYN6"

# Home network side: VM traffic that left the router, and what the macvlan says
# about itself (ARP, ICMPv6 neighbour discovery)
UP_FILTER="(host ${VM_IP} and (icmp or $SYN4))"
UP_FILTER="$UP_FILTER or (arp and ether src ${VM_MACVLAN_MAC})"
UP_FILTER="$UP_FILTER or (icmp6 and ether src ${VM_MACVLAN_MAC})"
[ -n "$VM6" ] && UP_FILTER="$UP_FILTER or (host $VM6 and (icmp6 or $SYN6))"

# --- Capture ---------------------------------------------------------------------
# BusyBox has no "timeout": run both captures in the background, then kill them.
tcpdump -ni ${VM_DEV} -c 1000 "$VM_FILTER" > $TMP.vm 2>/dev/null &
pid_vm=$!
tcpdump -nei ${ROUTER_UP_DEV} -c 1000 "$UP_FILTER" > $TMP.up 2>/dev/null &
pid_up=$!
echo "capturing for ${SECS}s on ${VM_DEV} (VM side) and ${ROUTER_UP_DEV} (home network side) ..."
sleep "$SECS"
kill $pid_vm $pid_up 2>/dev/null
sleep 1

# --- Report ------------------------------------------------------------------------
echo
echo "=== VM side (${VM_DEV}): everything the VM sent, and what the router answered"
cut -c1-130 $TMP.vm
echo
echo "=== Home network side (${ROUTER_UP_DEV}): VM traffic that left the router, and macvlan ARP"
cut -c1-150 $TMP.up
echo
echo "Expect on the home network side: only public destinations, and ARP replies"
echo "for ${VM_IP} from ${VM_MACVLAN_MAC} - never ${ROUTER_LAN_IP}."
[ -n "$VM6" ] && echo "IPv6: neighbour advertisements from ${VM_MACVLAN_MAC} only for $VM6, no router advertisements."
rm -f $TMP.vm $TMP.up
