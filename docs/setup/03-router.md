# 3. OpenWrt router

Example values on this page come from `config.env.example`. Replace them with yours.

| | |
|---|---|
| FritzBox side | `eth0`, router `192.168.178.2` (fixed lease), FritzBox `192.168.178.1` |
| Proxmox side | `eth1` untagged = management `10.11.12.1/30`; `eth1.100` = the VM |
| VM | `192.168.178.250`, MAC `bc:24:11:00:00:01`, seen by the FritzBox as `02:00:00:00:00:fa` |

## <span class="step">3.1</span> Bootstrap the router

Starting point: **stock OpenWrt** freshly flashed, with your laptop on the router's LAN port
(on the Brume 2 that's `eth1`), and LuCI at `http://192.168.1.1`. Set a root password
when LuCI asks for one.

The goal of this step: the router's `lan` interface becomes a **DHCP client on
`eth0`** (the FritzBox side), with no bridge and without serving DHCP itself. You manage it from the home network from then on.

!!! warning "This step is a short CLI block on both paths"
    It reconfigures the very interface your laptop is connected through, so LuCI would
    lose the connection halfway through. Over SSH you paste it in one go, and it applies at the end.

=== ":material-mouse: UI"

    1. LuCI → **System → Administration → SSH-Keys**: add your public key (optional, but convenient).
    2. From your laptop: `ssh root@192.168.1.1`, then paste the block from the **CLI** tab.
    3. Move the cable: router `eth0` → FritzBox. Connect the laptop to the home network.
    4. In the FritzBox device list, find the router by its `eth0` MAC and give it its
       fixed address ([step 2.3](02-fritzbox.md#23-give-the-router-a-fixed-address)).
       Then open LuCI at `http://192.168.178.2`.

=== ":material-console: CLI"

    On the router (`ssh root@192.168.1.1`), paste this block:

    ```sh
    # lan = DHCP client on eth0 (FritzBox side), no bridge, no wan
    uci -q delete network.wan
    uci -q delete network.wan6
    for s in $(uci show network | sed -n "s/^network\.\(@device\[[0-9]*\]\)\.name='br-lan'$/\1/p" | sort -r); do
      uci delete "network.$s"; done
    uci set network.lan.device='eth0'
    uci set network.lan.proto='dhcp'
    uci -q delete network.lan.ipaddr
    uci -q delete network.lan.netmask
    uci -q delete network.lan.ip6assign
    # never hand out addresses into the FritzBox network
    uci set dhcp.lan.ignore='1'
    uci set dhcp.lan.dhcpv6='disabled'
    uci set dhcp.lan.ra='disabled'
    uci commit
    echo "now move the cable: eth0 -> FritzBox; applying in 10 s"; sleep 10; reload_config
    ```

    Move the cable to the FritzBox and give the router its fixed lease ([2.3](02-fritzbox.md#23-give-the-router-a-fixed-address)).
    From your workstation in the home network:

    ```sh
    ssh-copy-id root@192.168.178.2      # or add the key in LuCI
    ssh root@192.168.178.2 'apk update && apk add kmod-macvlan ethtool tcpdump'
    ```

!!! success "Expected result"
    `ssh root@192.168.178.2` works from the home network, and `ip -br addr` on the router
    shows `eth0` with `192.168.178.2/24` and `eth1` without an address.

---

=== ":material-mouse: UI"

    The **UI path** continues below with step 3.2. Do the steps in order and apply
    each one with **Save & Apply**. Five settings have no LuCI page and are marked
    **CLI-only**: paste those blocks into `ssh root@192.168.178.2`.

=== ":material-console: CLI"

    **On the CLI path, one command configures everything below:**

    ```sh
    ./deploy.sh
    ```

    It renders the config, copies it to the router, takes a backup, arms a 5-minute
    rollback, installs and reloads everything, runs `check.sh`, and asks whether to keep
    the result:

    ```
    ==> copying rendered files to root@192.168.178.2:/tmp/dmz-isolation-new
    ==> installing (backup + 300s automatic rollback)
    backup:   /root/dmz-isolation-backup-20261210-165006
    rollback: armed, restores in 300s unless you run: sh /etc/dmz-isolation/apply.sh keep
    Ruleset passes nftables check.

    APPLIED. Now run: sh /etc/dmz-isolation/check.sh
    ==> verifying
    Interfaces
      PASS  mv-vm exists with MAC 02:00:00:00:00:fa
      ...
    Result: 31 passed, 0 failed
    Keep the new configuration? Type 'keep' to keep it, anything else rolls back now:
    ```

    Type `keep`. Until the Proxmox host and the VM are configured (steps 4 and 5),
    the counters stay at zero. That's expected.

    The CLI tabs below show **the exact commands** for each part, if you'd rather
    understand or apply it by hand than run `deploy.sh`.

## <span class="step">3.2</span> Devices: VLAN for the VM, macvlan, no IPv6

!!! note "IPv6 comes later, if at all"
    This guide sets up the VM as IPv4 only first. If you want IPv6 for the VM, [step 8](08-ipv6.md)
    turns link-local IPv6 back on for `eth1.100` and `mv-vm`. `eth1` (management) stays without IPv6.

=== ":material-mouse: UI"

    **Network → Interfaces → Devices** tab.

    1. **`eth1`** → **Configure…** → **Advanced device options** → uncheck **Enable IPv6** → **Save**.
    2. **Add device configuration…**
        - Device type: **VLAN (802.1q)**
        - Base device: `eth1`
        - VLAN ID: `100`
        - Device name: `eth1.100`
        - Advanced device options → uncheck **Enable IPv6**
        - **Save**
    3. **Add device configuration…**
        - Device type: **MAC VLAN**
        - Base device: `eth0`
        - Mode: **Private** (prevent communication between MAC VLANs)
        - Device name: `mv-vm`
        - MAC address: `02:00:00:00:00:fa`
        - Advanced device options → uncheck **Enable IPv6**
        - **Save**
    4. **Save & Apply**.

=== ":material-console: CLI"

    ```sh
    uci set network.eth1dev=device
    uci set network.eth1dev.name='eth1'
    uci set network.eth1dev.ipv6='0'
    uci set network.vmvlan=device
    uci set network.vmvlan.type='8021q'
    uci set network.vmvlan.ifname='eth1'
    uci set network.vmvlan.vid='100'
    uci set network.vmvlan.name='eth1.100'
    uci set network.vmvlan.ipv6='0'
    uci set network.mvvm=device
    uci set network.mvvm.type='macvlan'
    uci set network.mvvm.ifname='eth0'
    uci set network.mvvm.mode='private'
    uci set network.mvvm.name='mv-vm'
    uci set network.mvvm.macaddr='02:00:00:00:00:fa'
    uci set network.mvvm.ipv6='0'
    uci commit network
    ```

!!! note "`Resource busy` when creating the macvlan"
    `eth0` is still a bridge port. A macvlan can't sit on a port that belongs to a bridge.
    Repeat step 3.1: no `br-lan` may contain `eth0`.

## <span class="step">3.3</span> Interfaces: mgmt, dmz, dmz_uplink

=== ":material-mouse: UI"

    **Network → Interfaces → Add new interface…** three times:

    | Name | Protocol | Device | Settings |
    |---|---|---|---|
    | `mgmt` | **Static address** | `eth1` | IPv4 address `10.11.12.1`, netmask `255.255.255.252`. *Advanced Settings:* uncheck **Delegate IPv6 prefixes**. *DHCP Server:* don't set one up |
    | `dmz` | **Unmanaged** | `eth1.100` | *Advanced Settings:* uncheck **Delegate IPv6 prefixes** |
    | `dmz_uplink` | **Unmanaged** | `mv-vm` | *Advanced Settings:* uncheck **Delegate IPv6 prefixes** |

    Leave **Firewall Settings** empty for now: zones come in step 3.7. **Save & Apply**.

=== ":material-console: CLI"

    ```sh
    uci set network.mgmt=interface
    uci set network.mgmt.device='eth1'
    uci set network.mgmt.proto='static'
    uci set network.mgmt.ipaddr='10.11.12.1'
    uci set network.mgmt.netmask='255.255.255.252'
    uci set network.mgmt.delegate='0'
    uci set network.dmz=interface
    uci set network.dmz.device='eth1.100'
    uci set network.dmz.proto='none'
    uci set network.dmz.delegate='0'
    uci set network.dmz_uplink=interface
    uci set network.dmz_uplink.device='mv-vm'
    uci set network.dmz_uplink.proto='none'
    uci set network.dmz_uplink.delegate='0'
    uci commit network
    ```

## <span class="step">3.4</span> Routes and routing rules

=== ":material-mouse: UI"

    **Network → Routing → Static IPv4 Routes → Add**, twice:

    | | Route 1: to the VM | Route 2: the VM's uplink |
    |---|---|---|
    | Interface | `dmz` | `dmz_uplink` |
    | Route type | unicast | unicast |
    | Target | `192.168.178.250/32` | `0.0.0.0/0` |
    | Gateway | *(empty)* | `192.168.178.1` |
    | Advanced → Table | *(default)* | **custom: `100`** |
    | Advanced → On-link route | | **checked** |

    **IPv4 Rules → Add**, twice:

    | | Rule 1 | Rule 2 |
    |---|---|---|
    | Priority | `99` | `100` |
    | Incoming interface | `dmz` | `dmz` |
    | Source | `192.168.178.250/32` | `192.168.178.250/32` |
    | Destination | `192.168.178.0/24` | *(empty)* |
    | Table (lookup) | `main` | `100` |

    **Save & Apply**.

=== ":material-console: CLI"

    ```sh
    uci add network route
    uci set network.@route[-1].interface='dmz'
    uci set network.@route[-1].target='192.168.178.250/32'
    uci add network route
    uci set network.@route[-1].interface='dmz_uplink'
    uci set network.@route[-1].target='0.0.0.0/0'
    uci set network.@route[-1].gateway='192.168.178.1'
    uci set network.@route[-1].onlink='1'
    uci set network.@route[-1].table='100'
    uci add network rule
    uci set network.@rule[-1].in='dmz'
    uci set network.@rule[-1].src='192.168.178.250/32'
    uci set network.@rule[-1].dest='192.168.178.0/24'
    uci set network.@rule[-1].lookup='main'
    uci set network.@rule[-1].priority='99'
    uci add network rule
    uci set network.@rule[-1].in='dmz'
    uci set network.@rule[-1].src='192.168.178.250/32'
    uci set network.@rule[-1].lookup='100'
    uci set network.@rule[-1].priority='100'
    uci commit network
    ```

??? question "Why rule 99?"
    It's only needed for connections **the router itself** NATs to the VM (the optional
    SSH forward in [step 7](07-admin-access.md)). The VM's replies to those still carry the VM's source
    address when the routing decision is made, so without rule 99 they'd leave through the macvlan towards the
    FritzBox. With it they go out normally through `eth0`. It opens nothing: new connections
    from the VM to private addresses are still dropped by the firewall.

## <span class="step">3.5</span> Neighbours: proxy ARP and static entries :material-console: CLI-only

LuCI has no page for `config neighbor`. Paste this block on both paths. On the CLI path, `deploy.sh` already did it.

```sh
# static entries: the router never sends ARP requests on the VM side or on the macvlan
uci add network neighbor
uci set network.@neighbor[-1].interface='dmz'
uci set network.@neighbor[-1].ipaddr='192.168.178.250'
uci set network.@neighbor[-1].mac='bc:24:11:00:00:01'
uci add network neighbor
uci set network.@neighbor[-1].interface='dmz_uplink'
uci set network.@neighbor[-1].ipaddr='192.168.178.1'
uci set network.@neighbor[-1].mac='2c:91:ab:00:00:01'          # HOME_ROUTER_MAC
# proxy entries: answer ARP for exactly these two addresses
uci add network neighbor
uci set network.@neighbor[-1].interface='dmz'
uci set network.@neighbor[-1].ipaddr='192.168.178.1'
uci set network.@neighbor[-1].proxy='1'
uci add network neighbor
uci set network.@neighbor[-1].interface='dmz_uplink'
uci set network.@neighbor[-1].ipaddr='192.168.178.250'
uci set network.@neighbor[-1].proxy='1'
uci commit network && service network reload
```

!!! success "Expected result"
    ```sh
    ip neigh show proxy
    # 192.168.178.250 dev mv-vm proxy
    # 192.168.178.1 dev eth1.100 proxy
    ```
    netifd creates IPv4 proxy entries itself, so no hotplug script is needed. This was confirmed on OpenWrt 25.12.

## <span class="step">3.6</span> ARP behaviour (sysctl) :material-console: CLI-only

```sh
cat > /etc/sysctl.d/90-dmz-isolation.conf <<'EOF'
net.ipv4.conf.all.arp_ignore=1
net.ipv4.conf.all.arp_announce=2
net.ipv4.conf.all.proxy_arp=0
EOF
sysctl -p /etc/sysctl.d/90-dmz-isolation.conf
```

- `arp_ignore=1`: the macvlan never answers for the router's own `192.168.178.2`, and the VM side never answers for anything except the proxy entry.
- `arp_announce=2`: the router uses a matching source address in its ARP requests.

## <span class="step">3.7</span> Firewall zones

=== ":material-mouse: UI"

    **Network → Firewall → General Settings**

    1. **General Settings:** Input `drop`, Output `accept`, Forward `drop`, **Enable SYN-flood protection** on.
    2. **Zones**: edit the existing **`lan`** zone:
        - Name: `home`
        - Input `accept`, Output `accept`, Forward `reject`
        - **Masquerading** on
        - *Advanced Settings* → **Restrict Masquerading to given source subnets**: `10.11.12.2/32`
        - Covered networks: `lan`
        - **Allow forward to destination zones:** none. **Allow forward from source zones:** none.
    3. Delete the **`wan`** zone, if it still exists.
    4. **Add** zone `mgmt`: Input `drop`, Output `accept`, Forward `drop`, Covered networks `mgmt`, no forwardings.
    5. **Add** zone `dmz`: Input `drop`, Output **`drop`**, Forward `drop`, Covered networks **`dmz` and `dmz_uplink`**, no forwardings.
    6. **Traffic Rules** tab: delete the default rules (`Allow-DHCP-Renew`, `Allow-Ping`, `Allow-IGMP`, …). They belonged to the `wan` zone.
    7. **Save & Apply**.

=== ":material-console: CLI"

    `deploy.sh` replaces `/etc/config/firewall` with the rendered file. To build it by hand:

    ```sh
    cat > /etc/config/firewall <<'EOF'
    config defaults
    	option input 'DROP'
    	option output 'ACCEPT'
    	option forward 'DROP'
    	option synflood_protect '1'

    config zone
    	option name 'home'
    	list network 'lan'
    	option input 'ACCEPT'
    	option output 'ACCEPT'
    	option forward 'REJECT'
    	option masq '1'
    	list masq_src '10.11.12.2/32'

    config zone
    	option name 'mgmt'
    	list network 'mgmt'
    	option input 'DROP'
    	option output 'ACCEPT'
    	option forward 'DROP'

    config zone
    	option name 'dmz'
    	list network 'dmz'
    	list network 'dmz_uplink'
    	option input 'DROP'
    	option output 'DROP'
    	option forward 'DROP'
    EOF
    ```

## <span class="step">3.8</span> Forwarding rules (nft includes) :material-console: CLI-only

What the VM and the Proxmox host may forward is defined in three small nftables files,
which fw4 loads into the zone chains. LuCI can't create `config include` sections
with a chain position, so this is CLI on both paths.

```sh
mkdir -p /etc/dmz-isolation
NONPUB='{ 0.0.0.0/8, 10.0.0.0/8, 100.64.0.0/10, 127.0.0.0/8, 169.254.0.0/16, 172.16.0.0/12, 192.0.0.0/24, 192.168.0.0/16, 198.18.0.0/15, 224.0.0.0/3 }'

# VM -> internet: public destinations only
echo "iifname \"eth1.100\" oifname \"mv-vm\" ip saddr 192.168.178.250 ip daddr != $NONPUB counter accept comment \"vm-out\"" \
  > /etc/dmz-isolation/vm-out.nft

# internet -> VM: public sources, forwarded ports only
cat > /etc/dmz-isolation/vm-in.nft <<EOF
iifname "mv-vm" oifname "eth1.100" ip daddr 192.168.178.250 ip saddr != $NONPUB tcp dport { 443 } counter accept comment "vm-in tcp"
iifname "mv-vm" oifname "eth1.100" ip daddr 192.168.178.250 ip saddr != $NONPUB udp dport { 3478 } counter accept comment "vm-in udp"
EOF

# Proxmox host -> internet: DNS, HTTP(S), NTP
echo "iifname \"eth1\" oifname \"eth0\" ip saddr 10.11.12.2 ip daddr != $NONPUB meta l4proto { tcp, udp } th dport { 53, 80, 123, 443 } counter accept comment \"pve-updates\"" \
  > /etc/dmz-isolation/pve-updates.nft

for f in vm-out:forward_dmz vm-in:forward_dmz pve-updates:forward_mgmt; do
  uci add firewall include
  uci set firewall.@include[-1].type='nftables'
  uci set firewall.@include[-1].path="/etc/dmz-isolation/${f%%:*}.nft"
  uci set firewall.@include[-1].position='chain-pre'
  uci set firewall.@include[-1].chain="${f##*:}"
done
uci commit firewall
fw4 check && service firewall restart
```

!!! success "Expected result"
    `fw4 check` prints `Ruleset passes nftables check.`, and
    `nft list chain inet fw4 forward_dmz` shows the `vm-out` and `vm-in` rules with counters.

## <span class="step">3.9</span> Services: listen on the home network only

Out of the box, dropbear (SSH), uhttpd (LuCI) and dnsmasq listen on every interface.
The firewall already blocks them on `mgmt` and `dmz`. This step is the second layer:
they don't even listen there.

=== ":material-mouse: UI"

    1. **System → Administration → SSH Access** → **Interface:** `lan` → **Save & Apply**.
    2. **Network → DHCP and DNS → Devices & Ports**: **Listen interfaces:** `lan`, and turn on
       **Non-wildcard** (bind only to the configured interface addresses) → **Save & Apply**.
    3. **Network → Interfaces → lan → Edit → DHCP Server**: **Ignore interface** checked. The router must
       never hand out addresses into the FritzBox network.
    4. :material-console: **CLI-only**, the uhttpd listen address:
       ```sh
       uci -q delete uhttpd.main.listen_http
       uci -q delete uhttpd.main.listen_https
       uci add_list uhttpd.main.listen_http='192.168.178.2:80'
       uci add_list uhttpd.main.listen_https='192.168.178.2:443'
       uci commit uhttpd && service uhttpd restart
       ```

=== ":material-console: CLI"

    ```sh
    uci -q batch <<'EOF'
    set dropbear.@dropbear[0].Interface='lan'
    delete uhttpd.main.listen_http
    delete uhttpd.main.listen_https
    add_list uhttpd.main.listen_http='192.168.178.2:80'
    add_list uhttpd.main.listen_https='192.168.178.2:443'
    set dhcp.lan.ignore='1'
    set dhcp.lan.dhcpv6='disabled'
    set dhcp.lan.ra='disabled'
    delete dhcp.@dnsmasq[0].interface
    add_list dhcp.@dnsmasq[0].interface='lan'
    set dhcp.@dnsmasq[0].nonwildcard='1'
    commit
    EOF
    service dnsmasq restart; service uhttpd restart; service dropbear restart
    ```

!!! warning "The uhttpd address must not change"
    LuCI now only listens on `192.168.178.2`. That's why the router needs its fixed lease
    ([step 2.3](02-fritzbox.md#23-give-the-router-a-fixed-address)). SSH follows the interface, so it keeps
    working even if the address ever changes.

## <span class="step">3.10</span> Check the router

Both paths:

```sh
./render.sh && scp out/router/check.sh root@192.168.178.2:/etc/dmz-isolation/   # UI path: once
ssh root@192.168.178.2 sh /etc/dmz-isolation/check.sh
```

All checks except the counters should pass now. See [Verify](../verify.md) for what
each check means. Continue with the [Proxmox host](04-proxmox.md).
