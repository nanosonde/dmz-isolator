# Troubleshooting

All of these happened while building the reference setup. Each entry has the same parts:
**Symptom**, **Cause**, **Fix**.

| Symptom | Entry |
|---|---|
| Web UIs slow, pings lose packets | [Packet loss on the FritzBox port (EEE)](#packet-loss-on-the-fritzbox-port-eee) |
| `Resource busy` while setting up the router | [`Resource busy` when creating the macvlan](#resource-busy-when-creating-the-macvlan) |
| Port forward reaches the VM, but connections hang | [The VM keeps sending DHCP requests](#the-vm-keeps-sending-dhcp-requests-incoming-connections-hang) |
| `apt update` fails on the Proxmox host | [Proxmox gets no updates](#proxmox-gets-no-updates) |
| The isolation test reaches the Proxmox host | [The VM can reach the Proxmox host](#the-vm-can-reach-the-proxmox-host) |
| Certificate errors, or the hostname leads to the wrong device | [Certificate error / wrong device](#clients-get-a-certificate-error-reach-the-wrong-device) |
| IPv6 problems | [no address](#the-vm-gets-no-ipv6-address), [slow first packet](#the-first-ipv6-packet-after-a-pause-takes-about-2-seconds), [stops after a few minutes](#ipv6-works-right-after-deploying-then-stops-after-a-few-minutes), [no inbound](#ipv6-works-out-of-the-vm-but-not-into-it) |
| Everything else, or you want out | [Small things](#small-things), [Undo everything](#undo-everything) |

## Packet loss on the FritzBox port (EEE)

**Symptom:** web UIs on the router or behind it load slowly or time out. `ping` from or to the router
loses 5–25 %. Small packets mostly get through, large ones don't. `ethtool -S eth0` shows rising
`rx_fcs_errors` / `rx_short_errors`.

**Cause:** Energy Efficient Ethernet, offered by the FritzBox port. Seen with the Brume 2's MaxLinear
GPY211C at 1 Gbit/s (SGMII mode). The router reported `EEE status: disabled` the whole time, which was misleading.
Ruled out on the reference setup: cable, FritzBox port, the macvlan (identical loss without it), MTU, flow offloading.

**Fix:** turn off EEE on **all** FritzBox LAN ports ([step 2.1](setup/02-fritzbox.md#21-turn-off-energy-efficient-ethernet-eee)).
Check again after every FritzBox update or reset:

```sh
ethtool --show-eee eth0 | grep -A1 "Link partner advertised EEE"   # want: Not reported
ping -c50 -W1 192.168.178.1 | tail -2                               # want: 0% packet loss
```

## `Resource busy` when creating the macvlan

**Symptom:** creating `mv-vm` fails with `Resource busy`. `check.sh` reports `mv-vm exists … FAIL`.

**Cause:** the parent interface (`eth0`) is still a bridge port. A macvlan can't sit on a bridge port.

**Fix:** remove `eth0` from every bridge ([step 3.1](setup/03-router.md#31-bootstrap-the-router)).

## The VM keeps sending DHCP requests / incoming connections hang

**Symptom:** `watch-dmz.sh` shows `0.0.0.0.68 > 255.255.255.255.67` from the VM every 3 s. SYNs to the
forwarded port arrive at the VM, but get no SYN-ACK and no RST.

**Cause:** the VM's address was set by hand (`ifconfig`, `ip addr`) while its OS config still said DHCP.
On OpenWrt-based guests the `wan` interface then never comes up, so fw4 has no device in the `wan` zone.
Port redirects count 0, and the default `input DROP` swallows everything.

**Fix:** configure the address the OS's way ([step 5.1](setup/05-vm.md#51-network-settings)). Check in the VM:
`nft list chain inet fw4 dstnat | grep jump` must show `iifname "eth0" jump dstnat_wan`.

## Proxmox gets no updates

**Symptom:** `apt update` on the host can't resolve names.

**Cause:** the host's DNS points at the router (`10.11.12.1`) or the FritzBox. Neither answers it, by design.

**Fix:** use a public resolver ([step 4.2](setup/04-proxmox.md#42-dns)). Check: `getent hosts deb.debian.org`.

## The VM can reach the Proxmox host

**Symptom:** the isolation test reaches `10.11.12.2`, or the VM sees the host's IPv6 link-local address.

**Cause:** one of these:

- A `vmbr0.<VM_VLAN>` interface exists on the host, so the host itself is in the VM's VLAN.
- `vmbr0` has `bridge-vids 2-4094` and the VM's NIC has **no tag**.

**Fix:** delete the `vmbr0.<VM_VLAN>` interface; set the VM's tag and `bridge-vids <VM_VLAN>`.
Check with `bridge vlan show`: the VM's port on `vmbr0` must list only the VM's VLAN, and `vmbr0` must not list it
([step 4.4](setup/04-proxmox.md#44-check)).

## Clients get a certificate error / reach the wrong device

**Symptom:** some clients get a certificate warning or a different device's page when they open your hostname.

**Cause:** the hostname has an **AAAA** record that points somewhere else (on the reference setup: the FritzBox),
and those clients prefer IPv6.

**Fix:** either make DynDNS update IPv4 only ([step 6.3](setup/06-port-forwards.md#63-test-from-outside)), or give the VM
IPv6 and point the AAAA record at it ([step 8.5](setup/08-ipv6.md#85-dns-point-the-aaaa-record-at-the-vm)).

## The VM gets no IPv6 address

**Symptom:** with `ENABLE_IPV6=1`, the VM has no global IPv6 address.

**Fix:** work from the router towards the VM. The first step that fails is the cause:

1. `sh /etc/dmz-isolation/ipv6.sh show`: no `uplink addr` means `lan6` got nothing. Are router advertisements on in the FritzBox ([8.1](setup/08-ipv6.md#81-find-your-prefix))? `logread -e odhcp6c`.
2. `tcpdump -ni mv-vm icmp6 and 'ip6[40] = 134'`: router advertisements from the FritzBox arrive. Is their source `HOME_ROUTER_LL6`? If the FritzBox's link-local address isn't derived from its MAC, set `HOME_ROUTER_LL6` in `config.env`.
3. `tcpdump -ni eth1.100 icmp6`: odhcpd sends the relayed router advertisement to the VM. If not: `uci show dhcp | grep dmz`, `logread -e odhcpd`.
4. In the VM: is the interface ID set, and are router advertisements accepted (`wan6` up, not disabled)?

## The first IPv6 packet after a pause takes about 2 seconds

**Symptom:** after a quiet period, the first ping or connection over IPv6 is slow; the rest is fast.

**Cause:** the FritzBox has to resolve the VM's address first, and the kernel delays proxy NDP answers by up to 0.8 s by default.

**Fix:** `ipv6.sh` sets `proxy_delay` to 0 on `mv-vm`. Check: `cat /proc/sys/net/ipv6/neigh/mv-vm/proxy_delay` shows `0`.

## IPv6 works right after deploying, then stops after a few minutes

**Symptom:** IPv6 out of the VM *and* into it stops, including the replies to the VM's own pings. On the FritzBox
side of the router (`tcpdump -nei eth0 host <VM address>`) the VM's packets leave, but nothing comes back, not
even a neighbour solicitation for the VM's address.

**Cause:** **MLD snooping**. Step by step:

1. To reach the VM, the FritzBox sends a neighbour solicitation to the VM address's *solicited-node multicast group*
   (`ff02::1:ff00:fa` for `::fa`).
2. Switches, repeaters and the FritzBox's own switch forward a multicast group only to ports that have reported it.
3. The kernel joins that group on `mv-vm` for the proxy entry. But it can only report it if the router
   accepts the MLD queries (`dmz6-mld-query-in`) and may send the reports (`dmz6-mld-out`).
4. Without reports, the group times out after a few minutes, and the FritzBox's solicitations no longer reach the router.

**Fix:** both rules are part of this project. Check that they work:

```sh
sh /etc/dmz-isolation/check.sh | grep "NDP group"                    # PASS
nft list ruleset | grep -E 'dmz6-mld-(query-in|out)'                 # both count up, every ~2 minutes
tcpdump -nvei eth0 'ip6[6] = 0 and ether src 02:00:00:00:00:fa'      # report incl. ff02::1:ff00:fa
```

The FritzBox's note *"Wird verwendet, sobald sich das Gerät neu verbindet"* next to the device's IPv6 address
has nothing to do with it.

## IPv6 works out of the VM, but not into it

**Symptom:** the VM reaches the internet over IPv6, but connections to it over IPv6 fail.

**Cause and fix**, one of these:

- The FritzBox's IPv6 port opening is missing or uses the wrong interface ID ([8.4](setup/08-ipv6.md#84-fritzbox-open-the-ports-for-ipv6)).
- The service, or the VM's own port redirect, is IPv4 only ([8.3](setup/08-ipv6.md#83-the-vm)).
- You're testing from the home network. The router only lets **public** sources outside your prefix reach the VM,
  for IPv6 as for IPv4. Test from mobile data.

## Small things

**A port forward on the router works only sometimes.** If only *forwarded* traffic suffers and the router's own
LuCI is fine, check for packet loss first (EEE, above). Then capture both sides at once with `tcpdump -ni any tcp port 8006`.
If every packet is forwarded within microseconds in both directions, the router isn't the problem.

**`fw4` warns `unknown option 'name'` on includes.** Harmless. Older versions of this project set `option name` on
`config include`, which fw4 doesn't know. Remove it.

**BusyBox `ping: invalid number '0.5'`.** BusyBox `ping` only accepts whole seconds for `-i`. Use `-i 1`.

## Undo everything

```sh
ssh root@192.168.178.2 sh /etc/dmz-isolation/apply.sh rollback
```

This restores the backup from the last `apply.sh` run. Backups are kept in `/root/dmz-isolation-backup-*`, and
each contains a `restore.sh`.
