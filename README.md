# dmz-isolator

> **One VM in the DMZ. One NAT. Zero view of your LAN.**

<p align="center">
  <a href="https://nanosonde.github.io/dmz-isolator/"><img src=".github/assets/docs-home.png" alt="Documentation home page" width="49%"></a>
  <a href="https://nanosonde.github.io/dmz-isolator/setup/03-router/"><img src=".github/assets/docs-setup-cli.png" alt="Setup step with UI and CLI tabs, dark mode" width="49%"></a>
</p>
<p align="center"><b><a href="https://nanosonde.github.io/dmz-isolator/">Read the documentation →</a></b></p>

Expose **one Proxmox VM** to the internet behind a **home router without DMZ support**, such as a
**FritzBox**: with **one NAT**, real client IPs, and **no view of your home network**, even if the
VM is compromised.

A small OpenWrt router (tested: GL.iNet Brume 2 with stock OpenWrt 25.12) sits between the
FritzBox and the Proxmox host. The VM keeps an address in the FritzBox subnet, so port
forwards work as usual, but its traffic is **routed** rather than bridged. Proxy ARP for
exactly one address, a macvlan with its own MAC, policy routing and three fw4 zones keep
it isolated from everything private. Optionally, the VM also gets **IPv6** from your LAN prefix,
with proxy NDP for that one address, following prefix changes on its own.

```
Internet ── FritzBox 192.168.178.1 (the only NAT) ── home network (unchanged)
                │ eth0
           OpenWrt router ── eth1 untagged ── Proxmox host mgmt 10.11.12.2/30
                           └─ eth1 VLAN 100 ── VM 192.168.178.250 (port forwards land here)
```

## Who this is for

This is a workaround for a **consumer router without DMZ support**: no VLANs, no extra firewall
zones, no real DMZ port. The FritzBox is the common example. Its guest LAN can't receive port
forwards, and a routed subnet still shows up as part of the home network.

**If your router can do this already, you don't need this project.** OpenWrt, OPNsense/pfSense,
UniFi, MikroTik and similar can put the VM in its own VLAN and firewall zone directly, which is
simpler and cleaner than an extra box. Use that instead.

Apart from the setup screens in the docs, nothing here depends on the FritzBox. Any router that
forwards ports to a LAN address works the same way.

## Quick start (CLI)

```sh
cp config.env.example config.env    # fill in your values
./render.sh                          # validate and render
./deploy.sh                          # install with backup + 5-minute rollback, check, keep
```

**Documentation:** <https://nanosonde.github.io/dmz-isolator/>, a step-by-step guide with every step as **UI** *and* **CLI**, covering FritzBox, Proxmox, OpenWrt and the VM. The sources are in [`docs/`](docs/index.md). Build them locally:

```sh
python3 -m venv .venv && .venv/bin/pip install mkdocs-material
.venv/bin/mkdocs serve
```

## What's verified

On the reference hardware: `check.sh` passes 31 of 31 checks (50 of 50 with IPv6 on), and packet captures on both sides of the
router confirm that the VM reaches public addresses only, gets ARP answers for its gateway only,
and that nothing it sends to a private address leaves the router. See [Verify](docs/verify.md).

## Repository

| | |
|---|---|
| `config.env.example` | all values |
| `render.sh`, `deploy.sh` | render and deploy from your workstation |
| `templates/openwrt/` | router config templates |
| `router/` | `apply.sh` (backup / rollback), `check.sh`, `watch-dmz.sh`, `ipv6.sh` |
| `tests/isolation-test.sh` | run inside the VM |
| `docs/` | MkDocs Material documentation |
| `tools/screenshots.py` | retakes the README screenshots with Playwright |
| `CHANGELOG.md` | changes per release ([Keep a Changelog](https://keepachangelog.com/en/1.1.0/)) |

## License

MIT, see [LICENSE](LICENSE).

## Disclaimer

Provided **as is, without warranty**. Use at your own risk: the setup changes the
configuration of your router and Proxmox host, a mistake can lock you out or take your
network offline, and it comes with no security guarantee. Check the isolation in your own
network. Installing OpenWrt may void your device's warranty.

This is an independent project, **not affiliated with or endorsed by** FRITZ! GmbH (formerly
AVM), Proxmox Server Solutions GmbH, the OpenWrt project / Software Freedom Conservancy or
GL.iNet. FRITZ!, FRITZ!Box and FRITZ!OS are brands of FRITZ! GmbH. Proxmox® is a registered
trademark of Proxmox Server Solutions GmbH. OpenWrt is a registered trademark of Software
Freedom Conservancy. All other trademarks belong to their respective owners. Full text:
[Disclaimer](docs/disclaimer.md).
