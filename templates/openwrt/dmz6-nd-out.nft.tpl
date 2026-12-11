# /etc/dmz-isolation/dmz6-nd-out.nft -> fw4 chain output_dmz (only with ENABLE_IPV6=1)
#
# IPv6 packets FROM the router itself on the dmz devices. The router only takes
# part in neighbour discovery here; everything else stays dropped.
# No router advertisement ever goes towards the home network, and no router
# solicitation towards the VM.
#
#   hoplimit 255  sent on-link, not routed (required by neighbour discovery)

# --- VM side (${VM_DEV}) ---------------------------------------------------------
# Router advertisements: the home router's RA, relayed by odhcpd.
# Neighbour solicitations/advertisements: incl. duplicate address detection.
oifname "${VM_DEV}" ip6 hoplimit 255 icmpv6 type { nd-router-advert, nd-neighbor-solicit, nd-neighbor-advert } counter accept comment "dmz6-nd-vm-out"

# --- Home network side (${MACVLAN_DEV}) -------------------------------------------
# Router solicitations: the VM's, relayed by odhcpd.
# Neighbour solicitations/advertisements: proxy NDP answers for the VM's address,
# and duplicate address detection for the macvlan's link-local address.
oifname "${MACVLAN_DEV}" ip6 hoplimit 255 icmpv6 type { nd-router-solicit, nd-neighbor-solicit, nd-neighbor-advert } counter accept comment "dmz6-nd-uplink-out"

# --- Both sides -------------------------------------------------------------------
# Multicast listener reports: switches and repeaters with MLD snooping keep
# forwarding the solicited-node multicast for the VM's address (and for the
# link-local addresses) to this port. Sent from :: while the link-local address
# is still tentative.
oifname { "${VM_DEV}", "${MACVLAN_DEV}" } ip6 saddr { ::, fe80::/10 } icmpv6 type { mld-listener-report, mld2-listener-report } counter accept comment "dmz6-mld-out"
