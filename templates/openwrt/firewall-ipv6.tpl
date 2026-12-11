# IPv6: VM <-> internet. Rewritten by /etc/dmz-isolation/ipv6.sh with the
# current prefix; without a known prefix it is empty, and nothing passes.
config include
	option type 'nftables'
	option path '/etc/dmz-isolation/vm6.nft'
	option position 'chain-pre'
	option chain 'forward_dmz'

# IPv6: the neighbour discovery the router itself needs on the dmz devices
config include
	option type 'nftables'
	option path '/etc/dmz-isolation/dmz6-nd-in.nft'
	option position 'chain-pre'
	option chain 'input_dmz'

config include
	option type 'nftables'
	option path '/etc/dmz-isolation/dmz6-nd-out.nft'
	option position 'chain-pre'
	option chain 'output_dmz'
