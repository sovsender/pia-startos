# PIA Relay

## Documentation

- [PIA manual connections](https://github.com/pia-foss/manual-connections/blob/master/README.md) — how PIA's own WireGuard and port forwarding scripts work.
- [Outbound traffic in StartOS](https://github.com/Start9Labs/start-technologies/blob/master/projects/start-os/docs/src/outbound-traffic.md) — choosing which gateway a service uses.

## What you get on StartOS

PIA Relay keeps a connection to Private Internet Access open and reconnects it for you, so you never paste a new PIA config. It does not change anything by itself: you import one gateway into StartOS, then choose that gateway for each service you want to send through PIA. Services you leave alone keep using your normal connection.

## Getting set up

1. Complete the **Set PIA Login** prompt with your PIA username and password.
2. Optional: run **Choose Region** to pick a PIA location. The default picks the fastest one.
3. Start the service and wait for the **PIA Tunnel** check to turn green.
4. Run **Show Gateway Config** and copy or download the config.
5. In **System → Gateways**, add a gateway and paste that config. Import it once; it does not expire.
6. On each service you want to send through PIA, open its **Outbound Traffic** tab and choose the new gateway.
7. Leave the relay's own **Outbound Traffic** on **Use system gateway**, and never choose the relay's gateway for the whole system. The relay needs your normal connection to reach PIA.

## Using PIA Relay

- **View Status** shows the connected region, the **Exit address** (the public address services using the gateway appear from, the one StartOS and trackers see), the PIA server the relay connects to, which is a different address, and when the tunnel came up.
- **Choose Region** switches location. The connection restarts for a few seconds.
- **Set PIA Login** replaces the saved username and password.

## Accepting incoming connections (port forwarding)

Some services, such as a torrent client, work better when other people can connect to them. PIA can forward one port to you:

1. Run **Set Port Forwarding** and turn it on. PIA offers this in many regions but never in the United States; with **Automatic** region selection the relay picks only regions that offer it.
2. Run **Show Gateway Config** again. The config now carries an extra first line that lets the gateway accept incoming connections. StartOS reads that line only when a gateway is added, so if the relay gateway is already in StartOS, **Update config** is not enough; remove it and add it again:
   1. Stop the services that use the relay gateway, so nothing goes out over your home connection meanwhile, and on each one's **Outbound Traffic** tab choose a different gateway. StartOS refuses to remove a gateway that is in use, including the server's default outbound gateway.
   2. In **System → Gateways**, open the relay gateway's **More** menu and choose **Remove**.
   3. Choose **Add** and paste the new config. The gateway's type now reads **Inbound/Outbound**.
   4. Choose the gateway again on each service's **Outbound Traffic** tab, then start the services.
3. Run **View Status** and note the **Forwarded port**.
4. In the service that should accept connections, set its listening port to that number. For qBittorrent, run its **Set Peer Port** action.
5. In that service's **Interfaces** tab, open the interface (for qBittorrent, **BitTorrent Peers**), find the relay gateway's section and switch on its **Public** IPv4 address. StartOS then asks for a port forwarding rule; the relay already provides it, so its port test shows a check. If the relay gateway has no section there, it is still **Outbound Only** (see step 2).

PIA keeps the same port for about two months, then gives a new one. When **View Status** shows a different port, repeat step 4.

The relay keeps one connection to PIA for as long as it works, so services using the gateway keep the same public address. When it reconnects, after an update, a restart or PIA not answering for three minutes, it reuses its PIA key, which keeps the same address. The address can still change: when PIA no longer accepts the old key, for example after the relay was stopped for a long time, or when you change the region, the PIA account or port forwarding. StartOS treats a changed public address as a new one and keeps it switched off, so the service stops accepting connections (a tracker reports "rejected") until you repeat step 5 and switch on the new address, the one **View Status** shows as the **Exit address**. Services that register the address elsewhere, such as a private tracker's seedbox IP, need updating too. During a reconnect, services using the gateway have no connection rather than falling back to your normal one.

If the relay or the PIA tunnel is down, services using its gateway lose their connection until it is back. Nothing is rerouted through your home connection.

The relay carries IPv4 only. IPv6 traffic from services using the gateway is dropped.

## Limitations

- Port forwarding gives one port, chosen by PIA, and not in United States regions.
- Your PIA password, and the key of the relay's current PIA connection, are stored in this service's data and included in its backups.
- Do not enable a public address on the **Relay Endpoint** interface. It only needs to be reachable from your own server.
