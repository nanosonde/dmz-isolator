# 2. FritzBox

The FritzBox has no command line, so both paths use its web UI here. The CLI
tabs show how to check the result from the router.

Menu names are given in German, followed by the English UI in parentheses.

## <span class="step">2.1</span> Turn off Energy Efficient Ethernet (EEE)

!!! danger "Do this first: it cost hours on the reference setup"
    With EEE offered on the FritzBox port, the Brume 2's 2.5G port (MaxLinear GPY211C,
    in SGMII mode at 1 Gbit/s) lost **10–25 % of all packets**, with rising
    `rx_fcs_errors`. Web UIs loaded slowly or not at all. The router reported EEE as
    *disabled* the whole time. Only turning EEE off **on the FritzBox** fixed it.

=== ":material-mouse: UI"

    1. Open **Heimnetz → Netzwerk → Netzwerkeinstellungen** (Home Network → Network → Network Settings).
    2. Open the LAN settings (**LAN-Einstellungen** / **Weitere Einstellungen**).
    3. Turn off **Energy Efficient Ethernet (EEE)**. The label and position vary by
       model and FRITZ!OS version, and on some models it's set **per LAN port**.
       Turn it off for **all** ports, so it doesn't matter which port the router is
       plugged into.
    4. **Übernehmen** (Apply). The LAN ports renegotiate their link, which takes a few seconds.

=== ":material-console: CLI"

    Once the router is connected, check what the FritzBox offers on that port:

    ```sh
    ethtool --show-eee eth0 | grep -A1 "Link partner advertised EEE"
    #   Link partner advertised EEE link modes:  Not reported     <- good
    ```

    If it still lists `100baseT/Full 1000baseT/Full`, the FritzBox still offers EEE on
    that port. EEE is only agreed when the link comes up, so restart the link after changing it:
    `ethtool -r eth0` (about 3 seconds without link).

## <span class="step">2.2</span> Reserve the VM's address

The VM will use a **static** address (`VM_IP`). Make sure the FritzBox never
hands it out to anything else.

=== ":material-mouse: UI"

    **Heimnetz → Netzwerk → Netzwerkeinstellungen → IPv4-Einstellungen**
    (Home Network → Network → Network Settings → IPv4 Settings). Note the DHCP range
    (default `.20`–`.200`), and pick `VM_IP` **outside** it, e.g. `192.168.178.250`.

=== ":material-console: CLI"

    From the router, once it's connected, check that nobody answers for the address:

    ```sh
    arping -I eth0 -c 3 192.168.178.250    # want: "Received 0 response(s)"
    ```

## <span class="step">2.3</span> Give the router a fixed address

Do this as soon as the router is connected ([step 3.1](03-router.md#31-bootstrap-the-router)).
The router's web UI and SSH are bound to this address later, so it must never change.

=== ":material-mouse: UI"

    1. **Heimnetz → Netzwerk → Netzwerkverbindungen** (Home Network → Network → Network Connections).
    2. Find the router (by its `eth0` MAC) → pencil icon.
    3. Turn on **Diesem Netzwerkgerät immer die gleiche IPv4-Adresse zuweisen**
       (Always assign this network device the same IPv4 address) and set `ROUTER_LAN_IP`.
    4. **OK**. Renew the router's lease (or reboot it) to pick up the address.

=== ":material-console: CLI"

    On the router, renew the lease and check the address:

    ```sh
    ifup lan; sleep 5; ip -4 -br addr show eth0    # want: ROUTER_LAN_IP
    ```

## <span class="step">2.4</span> Check your public IPv4

Port forwards over IPv4 only work if the FritzBox has a real public IPv4 address.

=== ":material-mouse: UI"

    **Internet → Online-Monitor**. If it shows **DS-Lite**, or an address starting with
    `100.64.`–`100.127.`, you're behind carrier-grade NAT and IPv4 port forwards won't
    work. Ask your ISP for a public IPv4 address first.

=== ":material-console: CLI"

    From any LAN machine:
    ```sh
    curl -4 -s https://ifconfig.co    # compare with the address in the Online-Monitor
    ```
