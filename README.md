<p align="center">
  <img src="icon.svg" alt="PIA Relay Logo" width="21%">
</p>

# PIA Relay on StartOS

> Everything not listed in this document should behave the same as upstream
> PIA's manual connection scripts. If a feature, setting, or behavior is not
> mentioned here, the upstream documentation is accurate and fully applicable —
> see the Documentation section of `instructions.md` for links.

PIA Relay keeps a [Private Internet Access](https://www.privateinternetaccess.com/) WireGuard connection alive and reconnects it automatically. It is a relay, not a client for one device: the user imports a static WireGuard config from it once as a StartOS gateway, and any service can then be pointed at that gateway. It is based on PIA's [manual-connections](https://github.com/pia-foss/manual-connections) scripts, rewritten as a daemon. This is a community package and is not made or endorsed by PIA.

---

## Table of Contents

- [Image and Container Runtime](#image-and-container-runtime)
- [Volume and Data Layout](#volume-and-data-layout)
- [File Models](#file-models)
- [Dependencies](#dependencies)
- [Network Access and Interfaces](#network-access-and-interfaces)
- [Installation and First-Run Flow](#installation-and-first-run-flow)
- [Actions](#actions)
- [Tasks](#tasks)
- [Health Checks](#health-checks)
- [Backups and Restore](#backups-and-restore)
- [Limitations and Differences](#limitations-and-differences)
- [Quick Reference for AI Consumers](#quick-reference-for-ai-consumers)

---

## Image and Container Runtime

One image, built from the repo `Dockerfile`: Alpine with `wireguard-go`, `wireguard-tools`, `iproute2`, `iptables`, `curl`, `jq` and `bash`. Upstream publishes no image. The manifest sets `virtualNetworking: true`, which gives the container the network privileges to create interfaces. Both interfaces use the host's kernel WireGuard module (confirmed on a StartOS box); `wireguard-go` is installed only as a fallback `wg-quick` uses if the module is missing.

| Property      | Value                                                                |
| ------------- | -------------------------------------------------------------------- |
| Image         | Built from the repo `Dockerfile`                                     |
| Architectures | x86_64, aarch64                                                      |
| Entrypoint    | `/usr/local/bin/pia-supervisor`, run as the container's init process |

| Subcontainer | Purpose                                                                           |
| ------------ | --------------------------------------------------------------------------------- |
| `pia`        | Runs the `configure-network` oneshot and the `pia` daemon; the one to `attach` to |

The container holds two WireGuard interfaces:

- `wg0` is a server with static keys on UDP 51820, tunnel address `10.45.0.1/24`. The StartOS gateway connects to it as `10.45.0.2`.
- `pia` is a client to PIA, created with `Table = off` so it adds no routes of its own.

Traffic arriving on `wg0` is routed by its own table (`51888`), whose only default route is `dev pia`, and is masqueraded out `pia`. Traffic the container starts itself, such as the PIA login, uses the normal route. The `FORWARD` policy is `DROP` and only `wg0` to `pia` is accepted. An `ip rule` with `unreachable` follows the lookup, so with `pia` down nothing falls through to `eth0`. These rules are installed before `wg0` comes up. IPv6 is disabled in the container.

With port forwarding on, two more chains carry inbound traffic: `nat PIA_PF` (jumped to from `PREROUTING -i pia`) DNATs TCP and UDP on the forwarded port to `10.45.0.2`, the StartOS end of `wg0`, keeping the port, and `filter PIA_PF` (jumped to from `FORWARD -i pia -o wg0`) accepts exactly that. Both stay empty until a port is bound and are flushed on every reconnect. The source address is not rewritten, so StartOS sees the real peer.

## Volume and Data Layout

One volume holds the stored settings, the static keys, and the rendered server config.

| Volume | Mount Point | Purpose                                         |
| ------ | ----------- | ----------------------------------------------- |
| `main` | `/data`     | Store, rendered `wg0` config, connection status |

| Path                    | Written by             | Contents                                                                                                                                                                                           |
| ----------------------- | ---------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `/data/store.json`      | StartOS actions        | PIA username and password, region, and the server and gateway WireGuard keypairs                                                                                                                   |
| `/data/wg0.conf`        | `main.ts`, `0600`      | The rendered server config: one `[Peer]`, the StartOS gateway                                                                                                                                      |
| `/data/pia.status`      | the supervisor         | JSON: state, message, region name, server IP, exit IP (`exitIp`, empty until measured), connection time, and `forwardedPort` (0 when none), `portExpiresAt`, `portMessage`. No credentials or keys |
| `/data/pia-server`      | the supervisor         | The `cn` of the server of the last working tunnel, tried first on the next connection                                                                                                              |
| `/data/pia-pf.json`     | the supervisor, `0600` | The forwarded port's signed payload and signature from `getSignature`, its port and expiry. Present only once port forwarding has been used                                                        |
| `/data/pia-tunnel.json` | the supervisor, `0600` | The last working PIA tunnel: its WireGuard config (including the PIA-side private key), server `cn` and IP, region, and the account, region and port-forwarding settings it was made for           |

The PIA login token exists only in memory. The PIA tunnel's config is written to `/run/pia.conf` (`0600`) to bring the interface up, and the working one is kept in `/data/pia-tunnel.json`, so the same PIA key is reused across reconnects and restarts until PIA stops accepting it.

## File Models

One file model, `store.json`, built with `z.looseObject`.

| File               | Model                              | Fields                                                                                                                                                                        |
| ------------------ | ---------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `/data/store.json` | `startos/fileModels/store.json.ts` | `piaUsername`, `piaPassword`, `region` (`auto` by default), `portForwarding` (`false` by default), `serverPrivateKey`/`serverPublicKey`, `clientPrivateKey`/`clientPublicKey` |

`main.ts` reads it with `.const()`, so any change restarts the service. The supervisor reads it with `jq` at each connection attempt and never writes it.

## Dependencies

None.

## Network Access and Interfaces

One interface, which carries the connection from StartOS's own gateway and nothing a browser opens.

| Interface      | Id      | Type | Container Port | Description                                      |
| -------------- | ------- | ---- | -------------- | ------------------------------------------------ |
| Relay Endpoint | `relay` | p2p  | 51820/udp      | Receives the connection from the StartOS gateway |

The binding exists so StartOS forwards a port to the container. The gateway config's endpoint is the binding's bridge address, resolved with `sdk.host.getBridgeAddress` (`10.0.3.1:<assigned port>`); that address is the same for traffic the server itself sends, and survives restarts and updates while the binding is unchanged. No public address should be enabled on this interface.

The gateway config has no IPv6 address and no `DNS` line. StartOS then drops outbound IPv6 for services using the gateway, and resolves their names through the gateway's fallback resolver (through the tunnel), not through the user's ISP.

The package itself must keep using the system gateway, and the user must never select this gateway system-wide. Otherwise the relay's own login and handshake traffic would route into its own tunnel.

### Port forwarding

With `portForwarding` on, the supervisor asks PIA for a forwarded port after each connection, following PIA's `port_forwarding.sh`: `getSignature` with the login token on the server's port 19999, then `bindPort` with the payload and signature, repeated every 15 minutes (PIA drops an unbound port). The API answers only through the tunnel, so a single `ip rule` (priority 99, TCP to the server's port 19999) sends that one destination through table `51888`; the WireGuard handshake to the same address still uses the normal route.

A payload is valid for two months and can be bound on any PIA server, so it is kept in `/data/pia-pf.json` and reused across reconnects and restarts until it has less than a day left. The port therefore stays the same for about two months and then changes. A failed `bindPort` with a saved payload falls back to a new signature (a new port). When PIA grants no port at all, the request is retried every five minutes.

Automatic region selection skips regions whose server-list entry lacks `port_forward: true` (PIA offers none in the United States). A chosen region without it connects without a port, and `portMessage` says so.

The gateway config gains the line `# inbound: yes`, which makes StartOS treat the gateway as inbound/outbound: its public address (the PIA exit IP, found by StartOS's own address check through the gateway) is listed on each service interface, where the user enables it. StartOS stores that choice as the exact IP and port (`enabled` in the binding's address info), so after the exit address changes the new address is listed switched off and StartOS stops forwarding the port: inbound connections are counted in `PIA_PF` and refused, as with an Outbound Only gateway. The user switches the new address on again. StartOS asks the gateway for the same external port as the interface's, and it cannot change the port PIA assigns, so the service's own port must equal the forwarded port (for qBittorrent, its Set Peer Port action). StartOS's automatic port mapping (PCP, NAT-PMP, UPnP) gets no answer from the relay and falls back to the static forward, which is what the relay provides.

StartOS reads `# inbound: yes` only when a gateway is added (`add_tunnel`); Update config (`update_tunnel`) keeps the type the gateway already has. A gateway imported before port forwarding was turned on therefore stays **Outbound Only** until it is removed and added again with the new config. The symptoms: the gateway has no section on any service interface, and inbound connections are counted in the relay's `PIA_PF` chains but refused by StartOS, which has no forward for `10.45.0.2` (the tracker or port checker reports "rejected" rather than a timeout).

## Installation and First-Run Flow

On first install `seedKeys` generates two WireGuard keypairs (the server's and the gateway's) in a temporary subcontainer and stores them. They are never regenerated. The critical task **Set PIA Login** appears until a username and password are stored. Until then `main.ts` throws and the service does not start.

After that: start, wait for the **PIA Tunnel** check, run **Show Gateway Config**, import it under System → Gateways, and select it on each service's Outbound Traffic tab.

On start the supervisor installs the firewall and routing, brings up `wg0`, then loops. It first tries the saved tunnel in `/data/pia-tunnel.json`, if its account, region and port-forwarding settings still match: bring up `pia` with the saved config, wait up to 15 seconds for a handshake, then ask an echo-IP service through the tunnel which address it sees (`ipconfig.io`, then `ifconfig.co`, the services StartOS uses for its own address check), because a handshake shows only that PIA still knows the key, not that it routes for it. The request goes through two temporary `ip rule`s, priority 97 to route that one address through the tunnel and 98 to block it otherwise, so it can never leave through `eth0` and report your home address. The answer is the exit address, kept in the status file. If neither service answers, PIA's server list fetched the same way stands in for the check, so an outage of those services never discards a working key. A new key's tunnel is measured the same way once it is up; if neither service answers, the tunnel is kept, View Status shows the exit address as not available yet, and the supervisor asks again every five minutes. This needs no login. If that fails, the saved tunnel is deleted and the supervisor does what PIA's scripts do: log in (token valid 24 hours), choose a server, register a new key with `addKey`, bring up `pia`, wait up to 30 seconds for a handshake. Either way it then keeps the tunnel for as long as it handshakes, with no scheduled renewal: the login token is needed only to register a key or request a port, and PIA's own `port_forwarding.sh` keeps binding a port through one tunnel for the port's two months.

PIA ties the exit address to the key: on a test server, the same key kept its exit address across new sessions after gaps of up to six minutes, while a new key on the same server could get a different one. A changed exit address breaks services that register it (a private tracker's seedbox IP) and must be switched on again in StartOS, so the key is reused rather than renewed. PIA's own scripts register a new key on every connection, so reuse relies on undocumented behaviour; if PIA stops honouring it, the relay falls back to a new key and the address changes, as before. How long PIA keeps an unused key is not known.

When no handshake arrives for 180 seconds the tunnel is rebuilt (a few seconds without a tunnel, during which the kill switch drops traffic): with the saved key first, then a new key on the server in `/data/pia-server`, then on the next ones in the list. A tunnel that failed within ten minutes counts against its server and skips the saved key. A new port signature after the token's 24 hours, or after reusing the saved key, logs in first.

## Actions

Five actions, all visible. What the OS cannot express:

| Action                | When                                                 | Notes                                                                                                                                                                                          |
| --------------------- | ---------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `set-login`           | First setup, or after the PIA password changes       | Rewrites `store.json` and restarts the service. Safe to repeat.                                                                                                                                |
| `choose-region`       | Any time                                             | Region list is fetched live from PIA when the form opens; if that fails only Automatic is offered. Restarts the service.                                                                       |
| `set-port-forwarding` | To accept inbound connections through PIA            | Toggles `portForwarding` and restarts the service. Turning it on changes the gateway config; a gateway already in StartOS must be removed and added again, since Update config keeps its type. |
| `show-gateway-config` | Once, to import the gateway; again only to re-import | Returns the same config every time, plus `# inbound: yes` while port forwarding is on. It contains the gateway's private key, so it is masked.                                                 |
| `view-status`         | Diagnosing                                           | Reads `/data/pia.status`: status, exit address, region, server, connection time and forwarded port. Only available while running.                                                              |

## Tasks

| Task        | Severity   | Raised when                           |
| ----------- | ---------- | ------------------------------------- |
| `set-login` | `critical` | No PIA username or password is stored |

## Health Checks

One check, `pia`, shown as **PIA Tunnel**. It runs `/usr/local/bin/pia-health`, which succeeds only when `wg0` exists and `pia` has handshaken within the last 180 seconds.

| Message                                    | Meaning                                                                |
| ------------------------------------------ | ---------------------------------------------------------------------- |
| `The relay server interface (wg0) is down` | The server interface failed to come up                                 |
| `Not connected to PIA: …`                  | The tunnel is down; the reason is the supervisor's last status message |
| `Waiting for the first handshake with PIA` | `pia` exists but has not handshaken yet                                |
| `No handshake with PIA for Ns`             | The tunnel is stale; the supervisor will rebuild it                    |

When up, the message names the forwarded port if there is one ("The PIA tunnel is up. Forwarded port: N"). A missing port with port forwarding on is not a failure; View Status shows why.

`Not connected to PIA` with a login message means the stored credentials were rejected or PIA could not be reached. Diagnose with `start-cli package attach pia -n pia -- cat /data/pia.status`.

## Backups and Restore

The whole `main` volume is backed up. This includes the PIA password, the static keys and the saved PIA tunnel with its key. Restoring keeps the same keys, so a gateway already imported into StartOS keeps working without being re-imported.

## Limitations and Differences

1. **The relay carries IPv4 only.** IPv6 is disabled in the container and the gateway config has no IPv6 address.
2. **One forwarded port, chosen by PIA.** It changes about every two months, and the service using it must be set to the same port by hand each time. Only TCP and UDP to that port are forwarded. Inbound through a package-provided gateway is not a documented StartOS pattern.
3. **The exit address can still change.** The relay reuses its PIA key to keep the address, but PIA may drop a key it has not seen for a long time, and a new key can bring a new address. Changing the region, the PIA account or port forwarding also starts with a new key. A changed address must be switched on again on each service interface that accepts inbound connections.
4. **The password is stored in the clear in the service's data and backups**, because PIA tokens last only 24 hours and a reconnect or a new port needs the password.
5. **No DNS line.** Services resolve through StartOS's fallback resolver, carried through the tunnel, not PIA's own resolver.
6. **Not a general WireGuard server.** One fixed peer, tunnel `10.45.0.0/24`, MTU 1420. The address is not configurable.
7. **Untested by Start9.** Using a package's own WireGuard server as a StartOS gateway is not a documented pattern.

---

## Quick Reference for AI Consumers

```yaml
package_id: pia
image: built from Dockerfile (Alpine)
architectures: [x86_64, aarch64]
subcontainers: [pia]
volumes:
  main: /data
file_models:
  - /data/store.json
state_files:
  - /data/pia.status
  - /data/pia-pf.json # forwarded-port payload, reused until a day before expiry
  - /data/pia-server # cn of the last working server
  - /data/pia-tunnel.json # last working PIA tunnel config and key, reused to keep the exit address
startos_managed_env_vars: []
dependencies: none
interfaces:
  relay: { type: p2p, port: 51820 }
actions:
  - set-login
  - choose-region
  - set-port-forwarding
  - show-gateway-config
  - view-status
tasks:
  - { action: set-login, severity: critical }
health_checks:
  - pia
```
