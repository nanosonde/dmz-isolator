# 1. Plan your values

Everything later depends on a handful of values. Collect them first and write
them into `config.env`, even if you follow the UI path: it's your
checklist, and `render.sh` can render the exact config for you to compare against.

```sh
git clone https://github.com/nanosonde/dmz-isolator.git && cd dmz-isolator
cp config.env.example config.env
```

## The values

| Variable | Example | Where to find it |
|---|---|---|
| `LAN_NET` | `192.168.178.0/24` | FritzBox: **Heimnetz → Netzwerk → Netzwerkeinstellungen → IPv4-Einstellungen** (Home Network → Network → Network Settings → IPv4 Settings) |
| `HOME_ROUTER_IP` | `192.168.178.1` | same page |
| `HOME_ROUTER_MAC` | `2c:91:ab:…` | on the router, once it's connected: `ip neigh show 192.168.178.1`. Or any LAN PC: `arp -a 192.168.178.1` |
| `ROUTER_LAN_IP` | `192.168.178.2` | the address you'll give the router as a **fixed lease** in the FritzBox ([step 2](02-fritzbox.md)) |
| `ROUTER_UP_DEV` / `ROUTER_DOWN_DEV` | `eth0` / `eth1` | `ip -br link` on the router. *Up* = cable to the FritzBox, *down* = cable to Proxmox |
| `VM_IP` | `192.168.178.250` | free, **outside** the FritzBox DHCP range (same IPv4 settings page). Check that it's free: `ping` it, and look in the FritzBox device list |
| `VM_MAC` | `bc:24:11:…` | Proxmox → VM → **Hardware → Network Device** → MAC address |
| `VM_VLAN` | `100` | any free VLAN ID 2–4094. Using the VM's ID is easy to remember |
| `VM_MACVLAN_MAC` | `02:00:00:00:00:fa` | invent one. The first byte must be `02` (locally administered) |
| `FWD_TCP_PORTS` / `FWD_UDP_PORTS` | `443` / `3478` | what your service needs from the internet |
| `MGMT_ROUTER_IP` / `MGMT_HOST_IP` | `10.11.12.1` / `.2` | keep these, unless the range is in use |
| `ROUTER_SSH` | `root@192.168.178.2` | CLI path: how your workstation reaches the router |
| `ENABLE_IPV6` | `0` | `1` gives the VM an IPv6 address from your LAN prefix ([step 8](08-ipv6.md)) |
| `VM_IP6_IID` | `::fa` | IPv6 only: the VM's interface ID. Its address becomes `<LAN /64>::fa` |
| `HOME_PREFIX6_LEN` | `56` | IPv6 only: FritzBox **Internet → Online-Monitor**, *IPv6-Präfix: …/56* |

!!! tip "Pick a macvlan MAC you'll recognise"
    A MAC like `02:00:c0:a8:b2:fa` (the VM's IP in hex: `c0.a8.b2.fa` = 192.168.178.250)
    makes it obvious in the FritzBox device list which address belongs to which device.

## Render and look at the result

=== ":material-mouse: UI"

    Optional, but useful: render the config once and keep `out/router/network` and
    `out/router/firewall` open next to LuCI. Every LuCI step in this guide produces one of the
    sections in these files.

    ```sh
    ./render.sh
    ```

=== ":material-console: CLI"

    ```sh
    ./render.sh
    ```

    `render.sh` checks every value (IP and MAC format, the locally administered bit on
    the macvlan MAC, VLAN range, port lists) and refuses to render if something is
    off. It refuses on the example MACs too, so you can't deploy placeholders by accident.

!!! success "Expected result"
    ```
    rendered into out/router/:
      90-dmz-isolation.conf
      apply.sh
      ...                      (15 files)
      watch-dmz.sh

    VM side:   eth1.100 (VLAN 100 on eth1), VM 192.168.178.250 / bc:24:11:…
    LAN side:  VM appears as 192.168.178.250 behind 02:00:00:00:00:fa
    IPv6:      off (ENABLE_IPV6=0)
    Next:      ./deploy.sh   (or copy the files by hand, see the docs)
    ```
