#!/bin/bash
# Exit 0 only when the StartOS-facing server (wg0) is up and the PIA tunnel
# (pia) has completed a WireGuard handshake recently.
set -u

STALE_SECONDS=180

if ! wg show wg0 >/dev/null 2>&1; then
  echo "The relay server interface (wg0) is down"
  exit 1
fi

if ! wg show pia >/dev/null 2>&1; then
  state=$(jq -r '.message // .state // "connecting"' /data/pia.status 2>/dev/null || echo connecting)
  echo "Not connected to PIA: $state"
  exit 1
fi

last=$(wg show pia latest-handshakes | awk '{print $2}' | head -1)
now=$(date +%s)
if [ -z "${last:-}" ] || [ "$last" -eq 0 ]; then
  echo "Waiting for the first handshake with PIA"
  exit 1
fi
age=$((now - last))
if [ "$age" -gt "$STALE_SECONDS" ]; then
  echo "No handshake with PIA for ${age}s"
  exit 1
fi

region=$(jq -r '.regionName // "PIA"' /data/pia.status 2>/dev/null || echo PIA)
port=$(jq -r '.forwardedPort // 0' /data/pia.status 2>/dev/null || echo 0)
port_message=$(jq -r '.portMessage // ""' /data/pia.status 2>/dev/null || echo "")
if [ "${port:-0}" -gt 0 ]; then
  echo "Connected to PIA ($region), forwarded port $port"
elif [ -n "$port_message" ]; then
  echo "Connected to PIA ($region). $port_message"
else
  echo "Connected to PIA ($region)"
fi
exit 0
