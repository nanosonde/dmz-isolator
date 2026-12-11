# Before you start

!!! warning "First check whether you need this at all"
    If your internet router can put a device in its own VLAN or firewall zone (OpenWrt,
    OPNsense/pfSense, UniFi, MikroTik, …), do that instead. This guide is for **consumer routers
    without DMZ support**, such as the FritzBox. It works with any router that can forward a port
    to a LAN address. Only the router screens in the guide are FritzBox-specific.

## Hardware

- [x] **FritzBox** (any current model) as your internet router.
- [x] **OpenWrt router with two Ethernet ports that are separate network interfaces.**
      They must show up as two devices (e.g. `eth0` and `eth1`) that are **not** ports of the
      same switch chip. A built-in switch forwards traffic between its ports in hardware, past
      any filtering.
- [x] **Proxmox VE host** with one network card (a second one doesn't hurt, but isn't needed).
- [x] Two network cables: FritzBox ↔ router, router ↔ Proxmox.
- [x] **Console access to the Proxmox host** (monitor and keyboard, IPMI, or a KVM-over-IP like PiKVM). Its management address changes during setup, and you will lose network access to it for a moment.

!!! example "Reference hardware: GL.iNet GL-MT2500 (Brume 2)"
    The Brume 2 has no switch chip. `eth0` (2.5G, MaxLinear GPY211C) and `eth1` (1G, MT7981 internal PHY)
    are both connected directly to the SoC. Flash **stock OpenWrt** (25.12 or later): the
    GL.iNet firmware uses a different network stack. This guide uses
    `eth0` → FritzBox and `eth1` → Proxmox.

    The Brume 3 (GL-MT5000) is **not** suitable: its LAN ports sit behind a switch chip.

## Software on the router

| Package | Why | Install |
|---|---|---|
| `kmod-macvlan` | the VM's own MAC towards the FritzBox | **required** |
| `ethtool` | checks the link and EEE (see [Troubleshooting](troubleshooting.md#packet-loss-on-the-fritzbox-port-eee)) | recommended |
| `tcpdump` | `watch-dmz.sh`, to see packets during the isolation test | recommended |

=== ":material-mouse: UI"

    LuCI → **System → Software** → **Update lists…**, then search for and install
    `kmod-macvlan`, `ethtool` and `tcpdump`.

=== ":material-console: CLI"

    ```sh
    # OpenWrt 25.12+ (apk)
    apk update && apk add kmod-macvlan ethtool tcpdump
    # OpenWrt 24.10 and older (opkg)
    opkg update && opkg install kmod-macvlan ethtool tcpdump
    ```

## On your workstation (CLI path only)

- `bash`, `envsubst` (package `gettext-base` on Debian/Ubuntu), `ssh` and `tar`.
- An SSH key on the router: LuCI → **System → Administration → SSH-Keys**, or `ssh-copy-id`.
  On OpenWrt, dropbear reads `/etc/dropbear/authorized_keys`.

## Your network must not already use these

| Range | Used for | Change in `config.env` |
|---|---|---|
| `10.11.12.0/30` | router ↔ Proxmox management link | `MGMT_*` |
| VLAN `100` | the VM's NIC | `VM_VLAN` |
| routing table `100` | the VM's uplink | `ROUTE_TABLE` |

## Time

About an hour the first time, most of it spent collecting values and waiting for
reboots. Re-deploying a change with `./deploy.sh` takes under a minute.
