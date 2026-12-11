# -----------------------------------------------------------------------------
# IPv6 (ENABLE_IPV6=1). The router learns the FritzBox LAN prefix on lan6
# (router advertisements only, no DHCPv6 address or prefix). From it,
# /etc/dmz-isolation/ipv6.sh derives the VM's address <LAN /64>$VM_IP6_IID and
# installs proxy NDP, neighbour entry and host route for exactly that address.
# -----------------------------------------------------------------------------
config interface 'lan6'
	option device '$ROUTER_UP_DEV'
	option proto 'dhcpv6'
	option reqaddress 'none'
	option reqprefix 'no'
	option peerdns '0'
	option delegate '0'
	option sourcerouting '0'

# The VM's IPv6 traffic leaves through $MACVLAN_DEV to the FritzBox's
# link-local address, like its IPv4 traffic through table $ROUTE_TABLE.
config route6
	option interface 'dmz_uplink'
	option target '::/0'
	option gateway '$HOME_ROUTER_LL6'
	option table '$ROUTE_TABLE'

config rule6
	option in 'dmz'
	option lookup '$ROUTE_TABLE'
	option priority '100'
