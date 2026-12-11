<!-- Glossary: shown as a tooltip wherever the term appears in the docs (abbr extension). -->
*[ARP]: Address Resolution Protocol: IPv4 asks "who has this IP?" and learns the MAC address to send to
*[NDP]: Neighbor Discovery Protocol: IPv6's replacement for ARP (neighbour solicitations and advertisements, router advertisements)
*[NS]: Neighbour solicitation: IPv6's "who has this address?"
*[NA]: Neighbour advertisement: the answer to a neighbour solicitation
*[RA]: Router advertisement: a router announces itself and the IPv6 prefix on the link
*[SLAAC]: Stateless address autoconfiguration: a device forms its IPv6 address from the prefix in the router advertisement
*[MLD]: Multicast Listener Discovery: how IPv6 devices report which multicast groups they want to receive
*[ULA]: Unique local address (fd00::/8): IPv6's private addresses, like 192.168.x.x
*[NAT]: Network address translation: rewriting addresses on the way through a router
*[SNAT]: Source NAT: the router rewrites the sender's address
*[DNAT]: Destination NAT: the router rewrites the destination address (a port forward)
*[CGNAT]: Carrier-grade NAT: the ISP shares one public IPv4 address between customers; port forwards can't work
*[DS-Lite]: Dual-Stack Lite: IPv6 plus IPv4 through the ISP's carrier-grade NAT; no public IPv4 address
*[VLAN]: Virtual LAN: separate networks on one cable, told apart by a tag in each frame
*[macvlan]: A virtual network interface on top of a real one, with its own MAC address
*[conntrack]: The kernel's connection tracking: it lets replies to an allowed connection through
*[fw4]: OpenWrt's firewall (based on nftables), configured in /etc/config/firewall
*[nftables]: The Linux packet filter that fw4 generates rules for
*[netifd]: OpenWrt's network daemon: sets up interfaces, routes and neighbour entries from /etc/config/network
*[odhcpd]: OpenWrt's DHCPv6 and router-advertisement daemon; here it only relays router advertisements to the VM
*[odhcp6c]: OpenWrt's DHCPv6 client; learns the LAN prefix for the router
*[LuCI]: OpenWrt's web interface
*[UCI]: Unified Configuration Interface: OpenWrt's config files in /etc/config and the uci command
*[EEE]: Energy Efficient Ethernet: power saving on idle links; caused heavy packet loss on the reference setup
*[DMZ]: Demilitarized zone: a network for internet-facing servers, separated from the private network
*[PHY]: The chip that drives an Ethernet port
*[IPMI]: Remote management with console access, built into many server boards
