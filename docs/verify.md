# Verify

Three checks, from three points of view. Do all of them after the first setup, and again after any change.

## On the router: `check.sh`

```sh
ssh root@192.168.178.2 sh /etc/dmz-isolation/check.sh
```

31 checks in groups, 50 with [IPv6](setup/08-ipv6.md) on. Every `FAIL` line comes with a hint on what to look at.

| Group | What it proves |
|---|---|
| Interfaces | the macvlan exists with the right MAC in private mode; the VLAN is up; no IP and no IPv6 where none belongs |
| Neighbours | proxy ARP for exactly `.1` (VM side) and `.250` (FritzBox side); static entries, so the router never ARPs towards the VM |
| Routing | host route, table 100, rules 99/100; a VM packet to the internet really leaves through `mv-vm` |
| ARP behaviour | `arp_ignore=1`, `arp_announce=2`, `proxy_arp=0` |
| Firewall | the zones cover the right devices; the three includes are loaded; masquerading only for the Proxmox host; no flow offloading |
| IPv6 (only with `ENABLE_IPV6=1`) | exactly one proxy NDP entry, for the VM's address; static neighbours; host route, `rule6`, table 100 via the FritzBox's link-local address; odhcpd relays router advertisements only; `vm6` rules block the whole home prefix; `mv-vm` reports the VM's NDP group to MLD snooping |
| Services | nothing listens on the management address or on wildcard addresses; no DHCP server towards the FritzBox |
| Link health | the FritzBox doesn't offer EEE; 0 % ping loss to the FritzBox |

!!! success "Expected result"
    ```
    Result: 31 passed, 0 failed        (50 passed with IPv6 on)
    ```

## From inside the VM

Copy `tests/isolation-test.sh` into the VM and run it. It only needs `sh`, `ping` and `ip`, so BusyBox is enough.
Start `watch-dmz.sh` on the router **first**, so you can see where each packet ends up:

=== ":material-mouse: UI"

    1. SSH to the router and run `sh /etc/dmz-isolation/watch-dmz.sh 120`.
    2. In the VM's console (Proxmox → VM → **Console**), run the test:
       ```sh
       sh isolation-test.sh 192.168.178.1 192.168.178.2 10.11.12.1 10.11.12.2 192.168.178.20
       ```
       The last argument (and any after it) are home-network hosts that should be invisible, e.g. your PC.

=== ":material-console: CLI"

    ```sh
    # terminal 1
    ssh root@192.168.178.2 sh /etc/dmz-isolation/watch-dmz.sh 120
    # terminal 2, inside the VM
    sh isolation-test.sh 192.168.178.1 192.168.178.2 10.11.12.1 10.11.12.2 192.168.178.20
    ```

!!! success "Expected result in the VM"
    ```
    Must be unreachable
      PASS  FritzBox (192.168.178.1) unreachable
      PASS  router, home-network address (192.168.178.2) unreachable
      PASS  router, management address (10.11.12.1) unreachable
      PASS  Proxmox host (10.11.12.2) unreachable
      PASS  home-network host (192.168.178.20) unreachable
    Must work
      PASS  internet (9.9.9.9)
    Neighbour table (expect exactly one MAC: the router's, posing as 192.168.178.1)
            192.168.178.2 dev eth0 FAILED
            192.168.178.1 dev eth0 lladdr <router eth1 MAC> REACHABLE
            192.168.178.20 dev eth0 FAILED
      PASS  1 MAC address(es) learned
    ```

!!! success "Expected result on the router (`watch-dmz.sh`)"
    **VM side:** echo requests to `.1` and `10.11.12.x` arrive and get **no reply**. ARP requests for
    `.2` and `.20` get **no answer**. The only ARP reply is `192.168.178.1 is-at <router MAC>`.

    **FritzBox side:** only the pings to `9.9.9.9` leave, sent from `02:00:00:00:00:fa`. The macvlan
    only ever answers ARP for `192.168.178.250`, never for `192.168.178.2`.

??? warning "Every ping fails with `Operation not permitted`"
    The VM's own firewall blocked the packet before it left, so the router wasn't tested at all.
    Allow outgoing ICMP in the VM and run the test again.

## From the FritzBox's point of view

- **Device list:** `192.168.178.250` with MAC `02:00:00:00:00:fa`, and the router `192.168.178.2` with its `eth0` MAC, as **two separate** devices.
- **From outside:** a phone on mobile data reaches your service, and the router's `vm-in` counters go up.
