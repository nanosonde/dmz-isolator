# /etc/dmz-isolation/vm-out.nft  -> fw4 chain forward_dmz (traffic arriving on ${VM_DEV})
# The VM may open connections to public IPv4 addresses only. Private and
# special ranges are refused, which also prevents route-back via the FritzBox
# into ${LAN_NET}. Replies come back through fw4's established rule.
iifname "${VM_DEV}" oifname "${MACVLAN_DEV}" ip saddr ${VM_IP} ip daddr != ${NONPUB} counter accept comment "vm-out"
