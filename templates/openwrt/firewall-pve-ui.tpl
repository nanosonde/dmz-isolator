# Proxmox web UI from the home network: $ROUTER_LAN_IP:$PVE_UI_PORT -> $MGMT_HOST_IP:8006
config redirect
	option name 'pve-ui'
	option src 'home'
	option proto 'tcp'
	option src_dip '$ROUTER_LAN_IP'
	option src_dport '$PVE_UI_PORT'
	option dest 'mgmt'
	option dest_ip '$MGMT_HOST_IP'
	option dest_port '8006'
	option target 'DNAT'
	option reflection '0'

# ...with source $MGMT_ROUTER_IP, so the host only ever sees the router.
config nat
	option name 'pve-ui-snat'
	option src 'mgmt'
	option proto 'tcp'
	option dest_ip '$MGMT_HOST_IP'
	option dest_port '8006'
	option target 'SNAT'
	option snat_ip '$MGMT_ROUTER_IP'
