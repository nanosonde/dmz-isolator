# 6. Port forwards on the FritzBox

The FritzBox forwards **directly to the VM's address**. The router is invisible on
this path: no second NAT, and the VM sees the visitor's real IP.

## <span class="step">6.1</span> Find the VM in the device list

=== ":material-mouse: UI"

    **Heimnetz → Netzwerk → Netzwerkverbindungen** (Home Network → Network → Network Connections).

    - There should be a device with IP **`192.168.178.250`** and MAC **`02:00:00:00:00:fa`** (the macvlan).
    - The router (`192.168.178.2`, its `eth0` MAC) must be a **separate** device.
    - Edit the VM's entry (pencil icon): give it a name and turn on **Diesem Netzwerkgerät immer die gleiche IPv4-Adresse zuweisen** (Always assign this network device the same IPv4 address).

    The VM only appears once it has sent traffic. `ping 9.9.9.9` inside the VM is enough.

=== ":material-console: CLI"

    On the router, watch the macvlan answer the FritzBox's ARP, and only for the VM's address:

    ```sh
    tcpdump -nei eth0 arp and ether src 02:00:00:00:00:fa
    # ... Reply 192.168.178.250 is-at 02:00:00:00:00:fa
    ```

## <span class="step">6.2</span> Add the port forwards

=== ":material-mouse: UI"

    **Internet → Freigaben → Portfreigaben → Gerät für Freigaben hinzufügen**
    (Internet → Permit Access → Port Sharing → Add Device for Sharing):

    1. **Gerät** (Device): the VM, or enter `192.168.178.250` by hand.
    2. Leave **Selbstständige Portfreigaben für dieses Gerät erlauben** (Permit independent port sharing, i.e. UPnP) **off**.
    3. **Neue Freigabe → Portfreigabe** (New Sharing → Port Sharing), once per port:

        | Field | TCP example | UDP example |
        |---|---|---|
        | Anwendung (Application) | *Andere Anwendung* (Other application) | *Andere Anwendung* |
        | Bezeichnung (Name) | `service-https` | `service-stun` |
        | Protokoll | **TCP** | **UDP** |
        | Port an Gerät (Port to device) | `443` bis `443` | `3478` bis `3478` |
        | Port extern gewünscht (IPv4) | `443` | `3478` |
        | Freigabe aktivieren für IPv4 | **on** | **on** |
        | Freigabe aktivieren für IPv6 | **off** (on only with [step 8](08-ipv6.md#84-fritzbox-open-the-ports-for-ipv6)) | **off** |

    4. **OK**, then **Übernehmen** (Apply).

    !!! danger "Don't use *Exposed Host*"
        It forwards every port to the VM. The router would still only pass the listed ports,
        but don't expose more than you need.

=== ":material-console: CLI"

    The FritzBox has no CLI for this. The port lists must match `FWD_TCP_PORTS` / `FWD_UDP_PORTS`
    in `config.env`. If you add a port later, add it in both places and run `./deploy.sh` again.

    Check what the router lets through:

    ```sh
    ssh root@192.168.178.2 cat /etc/dmz-isolation/vm-in.nft
    ```

## <span class="step">6.3</span> Test from outside

From a phone on **mobile data** (Wi-Fi off), open your service. On the router at the same time:

```sh
watch -n1 "nft list chain inet fw4 forward_dmz | grep vm-in"
```

The `vm-in tcp` counter goes up with every new connection.

!!! warning "Dynamic DNS with an IPv6 (AAAA) record"
    If your hostname also has an **AAAA** record, clients that prefer IPv6 won't reach the VM.
    Without [step 8](08-ipv6.md) it has no IPv6, so they end up at whatever device owns that address. On the reference setup that was the
    FritzBox, which answered with a self-signed certificate. Make your DynDNS update
    IPv4 only. For deSEC (`dedyn.io`) in the FritzBox DynDNS settings, for example:
    ```
    https://update.dedyn.io/?hostname=<domain>&myipv4=<ipaddr>&myipv6=
    ```
    Check: `getent ahostsv6 your.host.name` should return nothing.
    With [step 8](08-ipv6.md#85-dns-point-the-aaaa-record-at-the-vm), point the AAAA record at the VM instead.
