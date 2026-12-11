---
hide:
  - navigation
---

<div class="dmz-hero" markdown>

# dmz-isolator

<p class="tagline">One VM in the DMZ. One NAT. Zero view of your LAN.</p>

Put one internet-facing VM behind a home router without DMZ support, such as a FritzBox,
**with one NAT, with real client IPs, and with no view of your home network**, even if the
VM is compromised.

[Get started](prerequisites.md){ .md-button .md-button--primary }
[How it works](concepts.md){ .md-button }

</div>

!!! warning "Only for routers without DMZ support"
    This project is a workaround for a **consumer router without DMZ support**: no VLANs,
    no extra firewall zones, no real DMZ port. The FritzBox is the common example.

    **With a proper router you don't need any of this.** OpenWrt, OPNsense/pfSense, UniFi,
    MikroTik and similar can put the VM in its own VLAN and firewall zone directly. That is
    simpler, and it doesn't need an extra box. Use that instead.

    Apart from the FritzBox screens in the setup steps, nothing here depends on the FritzBox.
    Any router that forwards ports to a LAN address works the same way.

## What you get

A small OpenWrt router sits between the FritzBox and your Proxmox host:

- To the FritzBox, the VM looks like an ordinary device in the home network, so port forwards work as usual.
- But the VM isn't *in* the home network. The router *routes* its traffic instead of bridging it,
  so no other device ever sees the VM's packets, and the VM sees none of theirs.

```mermaid
flowchart LR
    internet((Internet)) --- hr["<span style='color:#fff'>FritzBox<br/>192.168.178.1<br/>the only NAT</span>"]
    hr --- lan["<span style='color:#fff'>Home network<br/>PCs, phones, mesh</span>"]
    hr -- "eth0" --- router["OpenWrt router<br/>routes, filters,<br/>answers ARP"]
    router -- "eth1 untagged<br/>10.11.12.0/30" --- host["<span style='color:#fff'>Proxmox host<br/>management</span>"]
    router -- "eth1 VLAN 100" --- vm["<span style='color:#fff'>Exposed VM<br/>192.168.178.250</span>"]
    classDef dmz fill:#c62828,color:#fff,stroke:#8e0000
    classDef mgmt fill:#1565c0,color:#fff,stroke:#003c8f
    classDef home fill:#2e7d32,color:#fff,stroke:#005005
    class vm dmz
    class host mgmt
    class lan,hr home
```

| | |
|---|---|
| :material-numeric-1-circle: **One NAT** | The FritzBox is the only NAT. Port forwards point straight at the VM, and the VM sees the real public client IP. |
| :material-eye-off: **No view of the LAN** | The VM gets no broadcasts, no ARP answers except one, and no route to any private address. It can't even learn which devices exist. |
| :material-lock: **Proxmox stays private** | The host's management link is a separate untagged `/30` that only the router can reach. The VM's NIC is in a VLAN the host isn't part of. |
| :material-update: **Updates still work** | The Proxmox host may reach the internet on DNS, HTTP(S) and NTP, and nothing else. |
| :material-backup-restore: **Safe to deploy** | Every change is installed with a backup and a 5-minute automatic rollback. A 31-point check script (50 with IPv6) tells you whether it's right. |

## Two ways through every step

Every setup step comes in two variants. Pick one, and every page follows your choice:

=== ":material-mouse: UI"

    Click through the FritzBox web UI, the Proxmox web UI and OpenWrt's LuCI.
    A few router settings have no LuCI page. For those, the guide gives you a
    short block to paste into an SSH session.

=== ":material-console: CLI"

    Fill in one `config.env`, run `./deploy.sh`, and the router is configured
    from templates, with backup, rollback and verification. Proxmox and the VM are
    configured with a few commands. The FritzBox has no CLI, so that part is UI only.

## Tested on

| Component | Version |
|---|---|
| Router | GL.iNet **GL-MT2500 (Brume 2)**, MaxLinear PHY, running **stock OpenWrt 25.12.6** (mediatek/filogic, kernel 6.12). Not the GL.iNet firmware. |
| FritzBox | a current model with a public IPv4 address (no DS-Lite) |
| Proxmox VE | 9.2 |
| VM | an OpenWrt-based headscale appliance. Any Linux guest works. |

Any OpenWrt router with two Ethernet ports that are **separate network
interfaces** (not two ports of one switch chip) should work. See
[Before you start](prerequisites.md).

!!! info "What was verified, and how"
    The CLI path was deployed and verified on the hardware above. `check.sh`
    passed 31 of 31 checks, and 50 of 50 with IPv6 on. Isolation was confirmed with packet captures on
    both sides of the router while the VM pinged every private address it
    could think of. The LuCI path produces the same UCI configuration, but it
    was not click-tested end to end. Run `check.sh` afterwards either way.
