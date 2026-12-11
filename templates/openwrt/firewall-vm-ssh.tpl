# SSH to the VM from the home network: $ROUTER_LAN_IP:$VM_SSH_PORT -> $VM_IP:22
config redirect
	option name 'vm-ssh'
	option src 'home'
	option proto 'tcp'
	option src_dip '$ROUTER_LAN_IP'
	option src_dport '$VM_SSH_PORT'
	option dest 'dmz'
	option dest_ip '$VM_IP'
	option dest_port '22'
	option target 'DNAT'
	option reflection '0'

# ...with source $HOME_ROUTER_IP, so the VM never sees a LAN address.
config nat
	option name 'vm-ssh-snat'
	option src 'dmz'
	option proto 'tcp'
	option dest_ip '$VM_IP'
	option dest_port '22'
	option target 'SNAT'
	option snat_ip '$HOME_ROUTER_IP'
