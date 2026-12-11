# 4. Proxmox host

The host gets **one VLAN-aware bridge** with:

- **the host's management address untagged**, on the `/30` link to the router;
- **the VM in VLAN `100`**, a VLAN the host itself is not a member of.

!!! danger "Have console access ready"
    After this step the host is only reachable through the router
    (`10.11.12.2`, via an SSH jump or the router's port forward). If anything goes
    wrong, you need its console: monitor and keyboard, IPMI or PiKVM.

Re-cable now: Proxmox NIC → router `eth1`.

## <span class="step">4.1</span> The bridge

=== ":material-mouse: UI"

    **Datacenter → *node* → System → Network**

    1. **Delete every `vmbr0.X` VLAN interface** you may have (e.g. `vmbr0.100`). The host must not
       have an interface of its own in the VM's VLAN.
    2. Edit **`vmbr0`**:

        | Field | Value |
        |---|---|
        | IPv4/CIDR | `10.11.12.2/30` |
        | Gateway (IPv4) | `10.11.12.1` |
        | IPv6/CIDR, Gateway (IPv6) | *empty* |
        | VLAN aware | **checked** |
        | Bridge ports | your NIC, e.g. `nic0` / `enp2s0` |
        | VLAN IDs *(Advanced)* | **`100`**, not the default `2-4094` |

    3. **OK**, then **Apply Configuration**. The web UI disconnects: from now on it's
       reachable at `https://10.11.12.2:8006` through the router ([step 7](07-admin-access.md)).

=== ":material-console: CLI"

    On the host's console, `/etc/network/interfaces`:

    ```text
    auto lo
    iface lo inet loopback

    iface nic0 inet manual

    auto vmbr0
    iface vmbr0 inet static
    	address 10.11.12.2/30
    	gateway 10.11.12.1
    	bridge-ports nic0
    	bridge-stp off
    	bridge-fd 0
    	bridge-vlan-aware yes
    	bridge-vids 100
    ```

    Make sure there's **no** `vmbr0.100` stanza. Then:

    ```sh
    ifreload -a
    ```

??? question "Why not `bridge-vids 2-4094`, and why no `vmbr0.100`?"
    - **`vmbr0.100`** puts the host itself into the VM's VLAN. Even without an IPv4 address it would get an
      IPv6 link-local address there, and it would answer ARP for `10.11.12.2` there too
      (Linux answers ARP for every local address on every interface by default). The VM could then reach the host's SSH and web UI.
    - **`2-4094`** lets every VLAN through `nic0`, and gives a VM NIC without a tag all of them as a trunk.
      With `100`, only what's needed is allowed.

## <span class="step">4.2</span> DNS

The router doesn't answer DNS on the management link (by design), and the FritzBox's DNS is a private
address. So the host needs a public resolver.

=== ":material-mouse: UI"

    **Datacenter → *node* → System → DNS → Edit**: DNS server 1 `9.9.9.9`, DNS server 2 `1.1.1.1`.

=== ":material-console: CLI"

    ```sh
    cat > /etc/resolv.conf <<'EOF'
    nameserver 9.9.9.9
    nameserver 1.1.1.1
    EOF
    ```

## <span class="step">4.3</span> The VM's NIC

=== ":material-mouse: UI"

    **VM → Hardware → Network Device → Edit**: Bridge `vmbr0`, **VLAN Tag `100`**.
    Note the **MAC address** here: it's `VM_MAC` in `config.env`.
    The Proxmox firewall checkbox may stay on.

=== ":material-console: CLI"

    ```sh
    qm config 100 | grep ^net0          # note the MAC: virtio=BC:24:11:..,bridge=vmbr0
    qm set 100 --net0 virtio=BC:24:11:00:00:01,bridge=vmbr0,tag=100
    ```

## <span class="step">4.4</span> Check

Start the VM, then on the host:

```sh
bridge vlan show
```

!!! success "Expected result"
    ```
    port              vlan-id
    nic0              1 PVID Egress Untagged
                      100
    vmbr0             1 PVID Egress Untagged
    tap100i0          1 PVID Egress Untagged     <- on fwbr100i0, not on vmbr0 (firewall on)
    fwbr100i0         1 PVID Egress Untagged
    fwpr100p0         100 PVID Egress Untagged   <- the VM's only port on vmbr0
    fwln100i0         1 PVID Egress Untagged
    ```
    - `vmbr0` must **not** list `100`.
    - The VM's port on `vmbr0` must list **only** `100`. That's `fwpr100p0` with the Proxmox firewall on, or `tap100i0` without it.
    - The `1` entries on `tap100i0`, `fwbr100i0` and `fwln100i0` belong to the small per-VM firewall bridge, not to `vmbr0`.

Also check that the host reaches the internet through the router:

```sh
ping -c3 10.11.12.1 && apt update
```
