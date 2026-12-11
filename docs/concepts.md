# How it works

The usual ways to put a server behind a FritzBox either share too much or cost
too much:

- **Plug it into the FritzBox network.** It can see and reach everything.
- **Use the FritzBox guest port.** You can't forward ports to guest devices.
- **Put it in its own subnet behind a router.** That means either double NAT, or a static route on the FritzBox, and then the subnet's devices still count as part of the home network.

This project takes a different route:

- The VM keeps an address **inside** the FritzBox subnet, so port forwards work as usual.
- A small router answers for it like a stand-in, so the VM never sits in the home network itself.
- The VM's traffic is **routed**, not bridged, and filtered by a normal stateful firewall.

## The four building blocks

### 1. A macvlan gives the VM its own face towards the FritzBox

The router creates a virtual interface `mv-vm` on its FritzBox-side port, with
a MAC address of its own (e.g. `02:00:00:00:00:fa`). The router answers ARP for
the VM's IP **only on that interface**. To the FritzBox, the VM is a separate
device with its own MAC, its own entry in the device list, and port forwards like
any other device. The router's own address stays on the real port's MAC, so the
FritzBox never mixes the two up.

### 2. Proxy ARP for exactly one address towards the VM

The VM is configured as if it sat in the FritzBox network: address
`192.168.178.250/24`, gateway `192.168.178.1`. The router answers the VM's ARP
request for `.1` with its own MAC, and **nothing else**. Every other ARP request
the VM sends goes unanswered. It can't discover other devices, and it can't
even send a packet to them, because without an ARP answer there's no MAC address to send to.

```mermaid
sequenceDiagram
    participant VM as VM 192.168.178.250
    participant R as Router (eth1.100)
    VM->>R: ARP who-has 192.168.178.1?
    R-->>VM: 192.168.178.1 is-at <router MAC>
    VM->>R: ARP who-has 192.168.178.20? (a PC)
    Note over R: no answer, ever
    VM->>R: ARP who-has 192.168.178.2? (the router itself)
    Note over R: no answer (arp_ignore=1)
```

### 3. Policy routing instead of a bridge

There's no bridge on the router. A host route sends `.250` to the VM's VLAN
interface. A routing rule sends everything **from** the VM out through the
macvlan, with the FritzBox as gateway. Broadcasts, multicast and unknown-unicast
floods can't cross a router, so the VM's segment stays silent by
construction, not because a filter rule happens to catch every frame.

### 4. A stateful firewall with three zones

| Zone | Interfaces | Input to the router | What may pass |
|---|---|---|---|
| <span class="zone home">home</span> | `eth0` (home network) | accept: management | port forwards on the router (optional) |
| <span class="zone mgmt">mgmt</span> | `eth1` untagged | drop | Proxmox host → internet on 53/80/123/443 |
| <span class="zone dmz">dmz</span> | `eth1.100` + `mv-vm` | drop | VM → **public** addresses only; public addresses → VM on the forwarded ports only (IPv4, and IPv6 if on) |

The VM may only reach **public** destinations. That one rule also closes the
classic hole of this design: the VM sending a packet for a LAN host to the
FritzBox, and the FritzBox routing it back into the LAN. The destination is
private, so the router drops it before it leaves.

## Packet walk-throughs

??? example "Internet visitor → VM (port forward)"
    1. Visitor `203.0.113.7` connects to your public IP on 443.
    2. The FritzBox's port forward rewrites the destination to `192.168.178.250`, looks up the MAC (the router's macvlan answers) and sends the frame to `mv-vm`.
    3. The router routes it to `eth1.100`. fw4 `forward_dmz`: public source and a forwarded port, so it's accepted.
    4. The VM sees the visitor's **real IP**. Its reply goes to its gateway `.1`, which is the router. Rule 100 sends it out through `mv-vm` to the FritzBox, and conntrack accepts it as established.

??? example "VM → internet"
    The VM sends to `.1`, which is the router. The destination is public, so fw4 accepts it and table 100 routes it out through `mv-vm`. The FritzBox NATs it as usual and sees the VM's own MAC as the source.

??? example "Compromised VM → your PC (blocked)"
    - **Directly:** the VM ARPs for `192.168.178.20` and gets no answer, so the packet is never sent.
    - **Through the gateway** (a static route or a raw socket aimed at `.1`'s MAC): the destination is private, so fw4 drops it on the router. Nothing reaches the FritzBox.
    - **Through IPv6:** by default IPv6 is disabled on every VM-facing interface of the router, so there's no path. With [IPv6 on](setup/08-ipv6.md), the router proxies NDP for the VM's one address only, and fw4 drops everything to or from your whole delegated prefix, ULAs and link-local addresses.

??? example "Proxmox host → apt mirror"
    The host's gateway is `10.11.12.1` (the router). `forward_mgmt` allows public destinations on 53/80/123/443. The `home` zone masquerades the host's packets behind the router's own LAN address. That double NAT is fine here: it's only the host's outgoing update traffic.

## What the VM can still learn

- That a gateway exists at `.1`, and its MAC (which is the router's, not the FritzBox's).
- Its own address and subnet mask, so it knows the home network's address range.
- Everything visible from the internet: your public IP.

It **can't** learn hostnames (the FritzBox's DNS is a private destination),
which devices exist (no ARP answers, no broadcasts), or the Proxmox management
address (a separate subnet with no route to it).
