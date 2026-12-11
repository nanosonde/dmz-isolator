# /etc/dmz-isolation/pve-updates.nft  -> fw4 chain forward_mgmt (traffic arriving on ${ROUTER_DOWN_DEV} untagged)
# The Proxmox host may reach public IPv4 addresses on these ports only.
# Masqueraded behind ${ROUTER_LAN_IP} by the home zone (masq_src).
iifname "${ROUTER_DOWN_DEV}" oifname "${ROUTER_UP_DEV}" ip saddr ${MGMT_HOST_IP} ip daddr != ${NONPUB} meta l4proto { tcp, udp } th dport { ${PVE_UPDATE_PORTS} } counter accept comment "pve-updates"
