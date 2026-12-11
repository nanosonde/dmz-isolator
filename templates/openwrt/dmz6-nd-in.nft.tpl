# /etc/dmz-isolation/dmz6-nd-in.nft -> fw4 chain input_dmz (only with ENABLE_IPV6=1)
#
# IPv6 packets TO the router itself on the dmz devices. The router only takes part
# in neighbour discovery here; everything else stays dropped.
#
#   hoplimit 255  sent on-link, not routed (required by neighbour discovery)
#   hoplimit 1    link-local multicast (MLD)

# --- VM side (${VM_DEV}) ---------------------------------------------------------
# Router solicitations: odhcpd answers with the relayed RA.
# Neighbour solicitations/advertisements: for the router's own link-local address.
# Router advertisements from the VM are not accepted.
iifname "${VM_DEV}" ip6 hoplimit 255 icmpv6 type { nd-router-solicit, nd-neighbor-solicit, nd-neighbor-advert } counter accept comment "dmz6-nd-vm-in"

# --- Home network side (${MACVLAN_DEV}) -------------------------------------------
# Router advertisements, from the home router only. odhcpd relays them to the VM.
# RAs from anything else on the home network (Pi, Thread border router, ...) are dropped.
iifname "${MACVLAN_DEV}" ip6 saddr ${HOME_ROUTER_LL6} ip6 hoplimit 255 icmpv6 type nd-router-advert counter accept comment "dmz6-ra-home-in"

# Neighbour solicitations/advertisements: the kernel's proxy NDP entry answers
# for the VM's address, and for nothing else.
iifname "${MACVLAN_DEV}" ip6 hoplimit 255 icmpv6 type { nd-neighbor-solicit, nd-neighbor-advert } counter accept comment "dmz6-nd-uplink-in"

# Multicast listener queries: the kernel answers with a report for the VM address's
# solicited-node group. Without these reports, switches and repeaters with MLD
# snooping stop forwarding the home router's neighbour solicitations for the VM,
# and the VM becomes unreachable over IPv6 a few minutes after every restart.
iifname "${MACVLAN_DEV}" ip6 saddr fe80::/10 ip6 hoplimit 1 icmpv6 type mld-listener-query counter accept comment "dmz6-mld-query-in"
