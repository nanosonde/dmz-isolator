# 7. Admin access

Three ways in. None of them lets the VM reach anything new.

| What | From where | Path | Who the target sees |
|---|---|---|---|
| Proxmox web UI | home network | `https://192.168.178.2:8006` (router port forward) | `10.11.12.1` (the router) |
| Proxmox SSH | home network | `ssh -J root@192.168.178.2 root@10.11.12.2` | `10.11.12.1` |
| SSH to the VM | home network | `ssh -p 2222 user@192.168.178.2` (router port forward) | `192.168.178.1`, so **no LAN address** |

## Proxmox web UI

Enabled by default (`ENABLE_PVE_UI_FORWARD="1"`).

=== ":material-mouse: UI"

    LuCI → **Network → Firewall**

    1. **Port Forwards → Add**:
        - Name `pve-ui`, Protocol **TCP**
        - Source zone **`home`**, External port `8006`
        - *Advanced Settings:* External IP address `192.168.178.2`
        - Destination zone **`mgmt`**, Internal IP address `10.11.12.2`, Internal port `8006`
        - *Advanced Settings:* **Enable NAT Loopback** off
    2. **NAT Rules → Add**:
        - Name `pve-ui-snat`, Protocol **TCP**
        - Outbound zone **`mgmt`**
        - Destination address `10.11.12.2`, Destination port `8006`
        - Action **SNAT**, Rewrite IP address `10.11.12.1`
    3. **Save & Apply**.

=== ":material-console: CLI"

    Set in `config.env`:
    ```sh
    ENABLE_PVE_UI_FORWARD="1"
    PVE_UI_PORT="8006"
    ```
    ```sh
    ./deploy.sh
    ```

!!! tip "Turn on two-factor authentication"
    The login page is now reachable from your whole home network, just as if the host were plugged into it.
    **Datacenter → Permissions → Two Factor**.

??? example "Alternative: SSH tunnel, nothing exposed"
    ```sh
    ssh -L 8006:10.11.12.2:8006 root@192.168.178.2
    # then open https://localhost:8006
    ```

## Proxmox SSH

Works without any extra setup: the router may connect to the host (`mgmt` output is ACCEPT).

=== ":material-mouse: UI"

    In your SSH client (e.g. PuTTY), set a **proxy / jump host**: `root@192.168.178.2`, and
    connect to `root@10.11.12.2`.

=== ":material-console: CLI"

    `~/.ssh/config`:
    ```text
    Host pve
        HostName 10.11.12.2
        User root
        ProxyJump root@192.168.178.2
    ```
    ```sh
    ssh pve
    ```

**Or with a port forward**, for clients that can't use a jump host. In `config.env`:

```sh
ENABLE_PVE_SSH_FORWARD="1"
PVE_SSH_PORT="2223"
```

Then `./deploy.sh`, and connect with `ssh -p 2223 root@192.168.178.2`. Like the web UI forward, it only works from the
home network, and the host sees `10.11.12.1` as the source, never your PC's address.

## SSH to the VM

Off by default (`ENABLE_VM_SSH_FORWARD="0"`). The router NATs the source to
`192.168.178.1`, the address the VM already knows, so the VM never learns which
internal device connects.

```mermaid
sequenceDiagram
    participant PC as PC 192.168.178.20
    participant R as Router
    participant VM as VM .250
    PC->>R: 192.168.178.2:2222
    R->>VM: from 192.168.178.1 → :22   (DNAT + SNAT)
    VM-->>R: to 192.168.178.1 (= the router, by proxy ARP)
    R-->>PC: from 192.168.178.2:2222   (conntrack undoes both)
```

=== ":material-mouse: UI"

    LuCI → **Network → Firewall**

    1. **Port Forwards → Add**: Name `vm-ssh`, TCP, Source zone **`home`**, External port `2222`,
       *Advanced:* External IP `192.168.178.2`; Destination zone **`dmz`**, Internal IP
       `192.168.178.250`, Internal port `22`; NAT Loopback off.
    2. **NAT Rules → Add**: Name `vm-ssh-snat`, TCP, Outbound zone **`dmz`**, Destination address
       `192.168.178.250`, Destination port `22`, Action **SNAT**, Rewrite IP address `192.168.178.1`.
    3. **Save & Apply**.

=== ":material-console: CLI"

    ```sh
    ENABLE_VM_SSH_FORWARD="1"     # in config.env
    VM_SSH_PORT="2222"
    ```
    ```sh
    ./deploy.sh
    ```

!!! note "How far this was verified"
    On the reference setup, the forward was verified as far as the VM: the SYN arrives with source
    `192.168.178.1`. The reply route was checked with `ip route get` (it leaves through `eth0`), but not with a live session,
    because SSH was off in that VM. `watch-dmz.sh` on the router shows the whole exchange.

In the VM: enable SSH, allow keys only, and allow TCP 22 from `192.168.178.1` only.
This needs [rule 99](03-router.md#34-routes-and-routing-rules). Without it, the replies leave through the macvlan.
