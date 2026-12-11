# Design decisions

Why it's built this way, and what was tried and rejected along the way.

## Starting point

The internet router is a **consumer router without DMZ support**: here a FritzBox, which has no VLANs,
no extra firewall zones and no real DMZ port. Everything below follows from that. A router that can
put a device in its own VLAN or zone would solve the problem directly, and none of this would be
needed.

## Requirements

1. The VM is reachable from the internet through **FritzBox port forwards**.
2. **No double NAT** for the VM. It sees real client IPs.
3. A compromised VM **can't see the internal network at all**: no connections, no device discovery, no hostnames.
4. The Proxmox host stays manageable and can install updates.
5. Home network, FritzBox and mesh repeater stay as they are.

## Rejected alternatives

| Approach | Why not |
|---|---|
| **FritzBox guest LAN port** | Port forwards to guest-network devices aren't possible. |
| **Own subnet behind the router, static route on the FritzBox** | Devices in the routed subnet still show up as LAN devices in the FritzBox. Not the separation we wanted. |
| **Double NAT** (DMZ subnet behind the router, forward to the router) | Ruled out by requirement 2. |
| **Router as plain NAT between FritzBox and LAN** | Puts the whole home network behind a second router: mesh and FritzBox features break. |
| **Filtering bridge** (nft `bridge` table on a transparent bridge) | Works, but isolation then depends on *every* filter rule being complete (MAC, ARP, IP, VLAN tags, route-back via the FritzBox). A missing rule is a silent layer-2 leak. Untested question: do bridge hooks see VLAN-tagged frames as expected? |
| **DHCP for the VM** | The router would need an address on the VM side (`.1` would break the router itself; any other address is information for the VM), plus a listening dnsmasq reachable from the VM. Static config, or cloud-init in Proxmox, gives the same convenience without either. |

## Why the routed design won

- **Isolation by construction.** There's no bridge, so no broadcast, multicast or unknown-unicast frame from
  the home network can ever reach the VM. A config mistake usually means "no connection",
  not "an unnoticed leak".
- **Normal stateful firewall** (fw4 zones) instead of stateless bridge rules.
- **The macvlan** keeps the FritzBox's view consistent: VM and router are two devices with two MACs.
- **No scripts:** netifd creates the IPv4 proxy ARP entries from `config neighbor … option proxy '1'`.

## Small decisions

- **3 zones, not 4.** The VM's two interfaces share the `dmz` zone. Every rule matches `iifname`/`oifname`
  explicitly, so the direction stays unambiguous, and per-rule counters show what came in and what went out.
- **One VLAN tag, not two.** The VM is tagged and management is untagged. The separation that matters is between
  the VM and the host *inside Proxmox*, and one tag is enough for that.
- **Public DNS for the host.** The router doesn't offer DNS on management. One less service, and no leak of local hostnames.
- **Services bound to the home network.** dropbear, uhttpd and dnsmasq don't even listen on the VM or management side, as a second layer behind the firewall.
- **SNAT for admin forwards.** The Proxmox UI forward rewrites the source to the router, and the VM SSH forward to
  `.1`, so neither target learns internal client IPs.

## IPv6

- **Proxy NDP for one address, not odhcpd's NDP relay.** The relay answers for every address it sees the VM use, so a compromised VM could claim a LAN client's address. The router computes the VM's address from the prefix and the configured interface ID, and proxies only that.
- **Router advertisements are relayed, not generated.** The VM learns the real prefix and its lifetimes from the FritzBox. The router accepts router advertisements only from the FritzBox's link-local address, and never sends one towards the home network.
- **A small script after all.** The prefix can change, so proxy entry, host route and forward rules are rewritten by `ipv6.sh` on hotplug events. Without a known prefix, it writes an empty rule file, so nothing passes (fail closed).
- **MLD is part of neighbour discovery here.** The router answers MLD queries on `mv-vm`, so snooping switches and repeaters keep forwarding the FritzBox's neighbour solicitations for the VM. Without that, IPv6 broke a few minutes after every restart.
- **The whole delegated prefix is blocked, not just the LAN /64**, so the FritzBox can't route the VM into the guest network or other subnets.

## Limits

- **IPv6 is optional** ([step 8](setup/08-ipv6.md)) and gives the VM one address. Its interface ID is fixed, so the VM can't move to another address in the LAN /64.
- The VM knows the home network's address range (from its own netmask) and the router's VM-side MAC.
- Anyone in the home network can reach the Proxmox login page if the UI forward is on: use 2FA, or the SSH tunnel.
- One VM. More VMs work the same way (one macvlan, neighbour entries and rules per VM), but the templates handle one.
