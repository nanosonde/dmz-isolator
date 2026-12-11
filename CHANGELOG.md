# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
Commit messages follow [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/).

## [Unreleased]

### Added

- Routed DMZ for one Proxmox VM behind a home router without DMZ support (tested with a FritzBox):
  the VM keeps an address in the home network, but an OpenWrt router routes and filters its
  traffic, with proxy ARP for exactly one address, a macvlan with its own MAC, policy routing
  and three fw4 zones (`home`, `mgmt`, `dmz`).
- `render.sh` renders the router configuration from `config.env` and validates every value.
- `deploy.sh` and `apply.sh`: install with backup and automatic rollback, then `keep` or `rollback`.
- `check.sh` on the router (31 checks, 50 with IPv6), `watch-dmz.sh` for packet captures on both
  sides of the router, and `tests/isolation-test.sh` for inside the VM.
- Optional IPv6 for the VM: one address from the LAN prefix, proxy NDP for exactly that address,
  router advertisements relayed by odhcpd, prefix changes followed by `ipv6.sh` and a hotplug hook,
  MLD queries answered so snooping switches keep forwarding neighbour solicitations.
- `ipv6.sh vmaddr` for publishing the VM's AAAA record with OpenWrt's `ddns-scripts`.
- Optional port forwards on the router from the home network: Proxmox web UI, Proxmox SSH and
  SSH to the VM, each with source NAT so the target never sees a LAN address.
- MkDocs Material documentation: every setup step as UI and CLI, verification, troubleshooting,
  design decisions, reference, and glossary tooltips.
- `tools/screenshots.py` retakes the README screenshots of the docs site with Playwright.
