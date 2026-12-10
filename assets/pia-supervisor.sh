#!/bin/bash
# Keeps two WireGuard interfaces up inside the container:
#
#   wg0  a static server. StartOS imports its client config once as an
#        outbound-only gateway. Its keys never change.
#   pia  a client to Private Internet Access. This script logs in, registers a
#        key and brings the tunnel up, then keeps that tunnel for as long as it
#        handshakes: PIA's token is needed only to register a key or ask for a
#        port, not to keep a tunnel. PIA ties the exit address to the key, so
#        the working tunnel's key and config are saved ($TUNNEL_FILE) and tried
#        first on the next start or reconnect; only when PIA no longer accepts
#        them does it register a new key, on the same server first
#        ($SERVER_FILE), then on the next.
#
# With port forwarding on, it also asks PIA for a forwarded port, keeps it
# bound every 15 minutes, and forwards that port from `pia` to the StartOS end
# of wg0. The port's signed payload is kept in $PF_FILE and reused across
# reconnects until it nears expiry, so the port stays the same.
#
# Everything that arrives on wg0 is forwarded out `pia` and nowhere else. The
# firewall policy and the routing table are installed before wg0 exists, so no
# packet can leave by another route while PIA is down.
set -u

STORE=/data/store.json
STATUS=/data/pia.status
SERVER_CONF=/data/wg0.conf
PIA_CONF=/run/pia.conf
SERVER_FILE=/data/pia-server
TUNNEL_FILE=/data/pia-tunnel.json
CA=/usr/local/share/pia/ca.rsa.4096.crt
SERVERLIST_HOST=serverlist.piaservers.net
SERVERLIST_URL="https://$SERVERLIST_HOST/vpninfo/servers/v6"
TOKEN_URL='https://www.privateinternetaccess.com/api/client/v2/token'
PF_FILE=/data/pia-pf.json
CLIENT_ADDRESS=10.45.0.2
TABLE=51888
PF_RULE_PRIORITY=99
CHECK_RULE_PRIORITY=97 # and the next one, a block behind it
ECHOIP_HOSTS="ipconfig.io ifconfig.co" # the services StartOS asks
EXIT_RETRY_SECONDS=300
PF_BIND_SECONDS=900
PF_REUSE_MARGIN=86400 # get a new port when the old one expires within a day
PF_RETRY_SECONDS=300
TOKEN_SECONDS=82800 # PIA tokens last 24 hours; log in again after 23
STALE_SECONDS=180
REUSE_HANDSHAKE_SECONDS=15
GRACE_SECONDS=60
POLL_SECONDS=10

connected_at=0
token_at=0
region_name=""
server_ip=""
server_cn=""
region_pf=true
pia_token=""
pf_port=0
pf_expires=""
pf_message=""
pf_bind_at=0
exit_ip=""
exit_retry_at=0
attempt=0
stopping=0

log() { echo "[pia] $*"; }

write_status() {
  # write_status <state> <message>
  local tmp="$STATUS.tmp"
  jq -n \
    --arg state "$1" \
    --arg message "$2" \
    --arg regionName "$region_name" \
    --arg server "$server_ip" \
    --argjson connectedAt "$connected_at" \
    --argjson forwardedPort "$pf_port" \
    --arg portExpiresAt "$pf_expires" \
    --arg portMessage "$pf_message" \
    --arg exitIp "$exit_ip" \
    '{state: $state, message: $message, regionName: $regionName, server: $server, exitIp: $exitIp, connectedAt: $connectedAt, forwardedPort: $forwardedPort, portExpiresAt: $portExpiresAt, portMessage: $portMessage}' \
    >"$tmp" 2>/dev/null && mv "$tmp" "$STATUS"
}

sleep_interruptible() {
  sleep "$1" &
  wait $!
}

# --- Firewall and routing: installed once, before wg0 comes up ---------------

setup_firewall() {
  sysctl -w net.ipv4.ip_forward=1 >/dev/null
  sysctl -w net.ipv4.conf.all.rp_filter=0 >/dev/null
  sysctl -w net.ipv4.conf.default.rp_filter=0 >/dev/null
  sysctl -w net.ipv6.conf.all.disable_ipv6=1 >/dev/null
  sysctl -w net.ipv6.conf.default.disable_ipv6=1 >/dev/null

  for tool in iptables ip6tables; do
    "$tool" -P FORWARD DROP
    "$tool" -F FORWARD
  done
  iptables -t nat -F POSTROUTING
  iptables -t mangle -F FORWARD

  iptables -A FORWARD -i wg0 -o pia -j ACCEPT
  iptables -A FORWARD -i pia -o wg0 -m conntrack \
    --ctstate RELATED,ESTABLISHED -j ACCEPT
  iptables -t mangle -A FORWARD -o pia -p tcp \
    --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu
  iptables -t nat -A POSTROUTING -o pia -j MASQUERADE

  # Port forwarding: connections to the forwarded port arriving on `pia` go to
  # the StartOS end of wg0. The chains stay empty until a port is bound.
  iptables -t nat -N PIA_PF 2>/dev/null || iptables -t nat -F PIA_PF
  iptables -t nat -D PREROUTING -i pia -j PIA_PF 2>/dev/null || true
  iptables -t nat -A PREROUTING -i pia -j PIA_PF
  iptables -N PIA_PF 2>/dev/null || iptables -F PIA_PF
  iptables -A FORWARD -i pia -o wg0 -j PIA_PF

  # Traffic from wg0 uses its own table. With `pia` down the table is empty and
  # the second rule makes the lookup fail, so it never falls through to eth0.
  ip rule del priority 100 2>/dev/null || true
  ip rule del priority 101 2>/dev/null || true
  ip rule add iif wg0 lookup "$TABLE" priority 100
  ip rule add iif wg0 unreachable priority 101
}

clear_port_forward() {
  iptables -t nat -F PIA_PF 2>/dev/null || true
  iptables -F PIA_PF 2>/dev/null || true
  ip rule del priority "$PF_RULE_PRIORITY" 2>/dev/null || true
  pf_port=0
  pf_expires=""
  pf_bind_at=0
}

teardown_pia() {
  clear_port_forward
  exit_ip=""
  ip route flush table "$TABLE" 2>/dev/null || true
  wg-quick down "$PIA_CONF" >/dev/null 2>&1 || true
  rm -f "$PIA_CONF"
}

cleanup() {
  stopping=1
  teardown_pia
  wg-quick down "$SERVER_CONF" >/dev/null 2>&1 || true
  ip rule del priority 100 2>/dev/null || true
  ip rule del priority 101 2>/dev/null || true
  iptables -F FORWARD 2>/dev/null || true
  iptables -t nat -F POSTROUTING 2>/dev/null || true
  iptables -t mangle -F FORWARD 2>/dev/null || true
  iptables -t nat -D PREROUTING -i pia -j PIA_PF 2>/dev/null || true
  iptables -t nat -X PIA_PF 2>/dev/null || true
  iptables -X PIA_PF 2>/dev/null || true
  write_status stopped "The relay is stopped"
  exit 0
}

# --- PIA API -----------------------------------------------------------------

# Prints a login token, or returns non-zero.
pia_login() {
  local user pass userfile passfile response token
  user=$(jq -r '.piaUsername // empty' "$STORE")
  pass=$(jq -r '.piaPassword // empty' "$STORE")
  if [ -z "$user" ] || [ -z "$pass" ]; then
    return 2
  fi
  userfile=$(mktemp)
  passfile=$(mktemp)
  chmod 600 "$userfile" "$passfile"
  printf '%s' "$user" >"$userfile"
  printf '%s' "$pass" >"$passfile"
  response=$(curl -sS --max-time 20 --request POST "$TOKEN_URL" \
    --form "username=<$userfile" \
    --form "password=<$passfile" 2>/dev/null)
  rm -f "$userfile" "$passfile"
  token=$(printf '%s' "$response" | jq -r '.token // empty' 2>/dev/null)
  [ -n "$token" ] || return 1
  printf '%s' "$token"
}

# Prints "<ip> <cn> <port forwarding true|false> <region name>" for the server
# to try on this attempt.
pick_server() {
  local region list candidates count index pf
  region=$(jq -r '.region // "auto"' "$STORE")
  pf=$(jq -r '.portForwarding // false' "$STORE")
  list=$(curl -fsS --max-time 20 "$SERVERLIST_URL" 2>/dev/null | head -1)
  [ -n "$list" ] || return 1

  if [ "$region" != "auto" ] &&
    printf '%s' "$list" |
      jq -e --arg id "$region" '.regions[] | select(.id == $id)' >/dev/null 2>&1; then
    # A chosen region: its WireGuard servers, in the order PIA lists them.
    candidates=$(printf '%s' "$list" | jq -r --arg id "$region" '
      .regions[] | select(.id == $id) | . as $r |
      $r.servers.wg[] | "\(.ip) \(.cn) \($r.port_forward // false) \($r.name)"')
  else
    # Automatic: regions ranked by connect time to their meta server. Virtual
    # (geo) locations are skipped because their latency says nothing about
    # where the traffic really exits.
    candidates=$(printf '%s' "$list" | jq -r --argjson pf "$pf" '
      .regions[] | select((.geo // false) == false)
      | select($pf == false or (.port_forward // false) == true)
      | select((.servers.wg // []) | length > 0)
      | "\(.servers.meta[0].ip)|\(.servers.wg[0].ip)|\(.servers.wg[0].cn) \(.port_forward // false)|\(.name)"' |
      xargs -P 20 -I{} bash -c '
        row="$1"
        meta=${row%%|*}
        rest=${row#*|}
        time=$(curl -o /dev/null -s --connect-timeout 1 \
          --write-out "%{time_connect}" "http://$meta:443") || exit 0
        echo "$time|$rest"' _ {} |
      sort -t'|' -k1,1n |
      awk -F'|' '{print $2" "$3" "$4}')
  fi

  # The server of the last good tunnel goes first, so a reconnect keeps the
  # same exit when it can. Only a server the current region choice would pick
  # anyway is preferred.
  local last
  last=$(cat "$SERVER_FILE" 2>/dev/null)
  if [ -n "$last" ] &&
    printf '%s\n' "$candidates" | awk -v cn="$last" '$2 == cn {found = 1} END {exit !found}'; then
    candidates=$(printf '%s\n' "$candidates" | awk -v cn="$last" '$2 == cn' | head -1
      printf '%s\n' "$candidates" | awk -v cn="$last" '$2 != cn')
  fi

  count=$(printf '%s\n' "$candidates" | grep -c .)
  [ "$count" -gt 0 ] || return 1
  index=$((attempt % count))
  printf '%s\n' "$candidates" | sed -n "$((index + 1))p"
}

# Registers a fresh key with the server and writes $PIA_CONF.
register_key() {
  local ip=$1 cn=$2 token=$3 priv pub response
  priv=$(wg genkey)
  pub=$(printf '%s' "$priv" | wg pubkey)
  response=$(curl -sS --max-time 20 -G \
    --connect-to "$cn::$ip:" \
    --cacert "$CA" \
    --data-urlencode "pt=$token" \
    --data-urlencode "pubkey=$pub" \
    "https://$cn:1337/addKey" 2>/dev/null) || return 1
  [ "$(printf '%s' "$response" | jq -r '.status // empty')" = "OK" ] || return 1

  (
    umask 077
    cat >"$PIA_CONF" <<EOF
[Interface]
PrivateKey = $priv
Address = $(printf '%s' "$response" | jq -r '.peer_ip')
Table = off
MTU = 1420

[Peer]
PublicKey = $(printf '%s' "$response" | jq -r '.server_key')
AllowedIPs = 0.0.0.0/0
Endpoint = $ip:$(printf '%s' "$response" | jq -r '.server_port')
PersistentKeepalive = 25
EOF
  )
}

# --- Port forwarding ---------------------------------------------------------

# pf_call <getSignature|bindPort> [curl -G data args...]: prints the JSON reply.
# PIA's port-forwarding API listens on the server's port 19999 and answers
# only through the tunnel, so that one destination is routed via `pia`.
pf_call() {
  local path=$1
  shift
  curl -sS --max-time 10 -G \
    --connect-to "$server_cn::$server_ip:" \
    --cacert "$CA" \
    "$@" \
    "https://$server_cn:19999/$path" 2>/dev/null
}

pf_bind() {
  local payload signature response
  payload=$(jq -r '.payload' "$PF_FILE")
  signature=$(jq -r '.signature' "$PF_FILE")
  response=$(pf_call bindPort \
    --data-urlencode "payload=$payload" \
    --data-urlencode "signature=$signature") || return 1
  [ "$(printf '%s' "$response" | jq -r '.status // empty' 2>/dev/null)" = "OK" ]
}

pf_new_signature() {
  local response decoded token
  # The tunnel can outlive the token it was opened with.
  if [ "$(($(date +%s) - token_at))" -ge "$TOKEN_SECONDS" ]; then
    token=$(pia_login) || return 1
    pia_token=$token
    token_at=$(date +%s)
  fi
  response=$(pf_call getSignature --data-urlencode "token=$pia_token") || return 1
  [ "$(printf '%s' "$response" | jq -r '.status // empty' 2>/dev/null)" = "OK" ] || return 1
  decoded=$(printf '%s' "$response" | jq -r '.payload' | base64 -d 2>/dev/null) || return 1
  (
    umask 077
    printf '%s' "$response" | jq -c \
      --argjson port "$(printf '%s' "$decoded" | jq '.port')" \
      --arg expiresAt "$(printf '%s' "$decoded" | jq -r '.expires_at')" \
      '{payload, signature, port: $port, expiresAt: $expiresAt}' >"$PF_FILE.tmp"
  ) && mv "$PF_FILE.tmp" "$PF_FILE"
}

# Seconds until the saved payload expires, or 0 when there is none.
pf_remaining() {
  local expires
  expires=$(jq -r '.expiresAt | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601' \
    "$PF_FILE" 2>/dev/null) || expires=""
  case "$expires" in
  '' | *[!0-9]*) echo 0 ;;
  *) echo $((expires - $(date +%s))) ;;
  esac
}

start_port_forward() {
  clear_port_forward
  if [ "$(jq -r '.portForwarding // false' "$STORE")" != "true" ]; then
    pf_message=""
    return 0
  fi
  if [ "$region_pf" = "false" ]; then
    pf_message="$region_name does not offer port forwarding. Choose another region, or Automatic."
    log "$pf_message"
    return 0
  fi

  ip rule add to "$server_ip" ipproto tcp dport 19999 lookup "$TABLE" \
    priority "$PF_RULE_PRIORITY"

  local bound=1
  if [ "$(pf_remaining)" -gt "$PF_REUSE_MARGIN" ] && pf_bind; then
    bound=0
  elif pf_new_signature && pf_bind; then
    bound=0
  fi
  if [ "$bound" -ne 0 ]; then
    pf_message="PIA did not grant a forwarded port on $region_name. Retrying."
    pf_bind_at=$(($(date +%s) + PF_RETRY_SECONDS))
    log "$pf_message"
    return 0
  fi

  pf_port=$(jq -r '.port' "$PF_FILE")
  pf_expires=$(jq -r '.expiresAt' "$PF_FILE")
  pf_bind_at=$(($(date +%s) + PF_BIND_SECONDS))
  pf_message="Forwarded port $pf_port"
  for proto in tcp udp; do
    iptables -t nat -A PIA_PF -p "$proto" --dport "$pf_port" \
      -j DNAT --to-destination "$CLIENT_ADDRESS"
    iptables -A PIA_PF -d "$CLIENT_ADDRESS" -p "$proto" --dport "$pf_port" -j ACCEPT
  done
  log "forwarding port $pf_port to StartOS"
}

# Re-binds the port every 15 minutes; PIA drops a port left unbound. A port
# about to expire, or one PIA refused earlier, is requested again.
keep_port_forward() {
  [ "$pf_bind_at" -gt 0 ] || return 0
  [ "$(date +%s)" -ge "$pf_bind_at" ] || return 0
  if [ "$pf_port" -eq 0 ] || [ "$(pf_remaining)" -le "$PF_REUSE_MARGIN" ]; then
    log "requesting a forwarded port"
    start_port_forward
    write_status connected "Connected to $region_name"
    return 0
  fi
  if pf_bind; then
    pf_bind_at=$(($(date +%s) + PF_BIND_SECONDS))
  else
    log "binding port $pf_port failed; retrying"
    pf_bind_at=$(($(date +%s) + 60))
  fi
}

# --- Connect and monitor -----------------------------------------------------

# Brings up `pia` from $PIA_CONF and waits up to $1 seconds for a handshake.
# Returns 2 when the interface would not come up, 1 without a handshake.
pia_up() {
  local limit=$1 waited=0 last
  wg-quick down "$PIA_CONF" >/dev/null 2>&1 || true
  wg-quick up "$PIA_CONF" >/dev/null 2>&1 || return 2
  ip route replace default dev pia table "$TABLE"
  while [ "$waited" -lt "$limit" ]; do
    last=$(wg show pia latest-handshakes | awk '{print $2}' | head -1)
    [ -n "${last:-}" ] && [ "$last" -gt 0 ] && return 0
    sleep_interruptible 1
    waited=$((waited + 1))
  done
  return 1
}

# Fetches a URL through the tunnel and prints the body. A block behind the
# tunnel route keeps the request off eth0.
through_tunnel() {
  local addr out rc
  addr=$(getent ahostsv4 "$1" | awk 'NR == 1 {print $1}')
  [ -n "$addr" ] || return 1
  clear_check_rules
  ip rule add to "$addr" lookup "$TABLE" priority "$CHECK_RULE_PRIORITY"
  ip rule add to "$addr" unreachable priority "$((CHECK_RULE_PRIORITY + 1))"
  out=$(curl -fsS --max-time 10 --resolve "$1:443:$addr" "$2" 2>/dev/null)
  rc=$?
  clear_check_rules
  printf '%s' "$out"
  return "$rc"
}

# Asks an echo-IP service, through the tunnel, which address it sees; sets
# $exit_ip.
measure_exit() {
  local host ip
  for host in $ECHOIP_HOSTS; do
    ip=$(through_tunnel "$host" "https://$host/ip" | tr -d '[:space:]')
    if printf '%s' "$ip" | grep -Eq '^([0-9]{1,3}\.){3}[0-9]{1,3}$'; then
      exit_ip=$ip
      return 0
    fi
  done
  return 1
}

# A handshake shows PIA still knows the key, not that it still routes for it.
# PIA's own server list stands in when the echo-IP services are down.
tunnel_carries() {
  measure_exit || through_tunnel "$SERVERLIST_HOST" "$SERVERLIST_URL" >/dev/null
}

clear_check_rules() {
  ip rule del priority "$CHECK_RULE_PRIORITY" 2>/dev/null || true
  ip rule del priority "$((CHECK_RULE_PRIORITY + 1))" 2>/dev/null || true
}

# The settings a saved tunnel was made for. A different account, region or
# port-forwarding choice makes it unusable.
tunnel_settings() {
  jq -c '{account: (.piaUsername // ""), region: (.region // "auto"),
    portForwarding: (.portForwarding // false)}' "$STORE"
}

save_tunnel() {
  (
    umask 077
    jq -n --rawfile conf "$PIA_CONF" --argjson settings "$(tunnel_settings)" \
      --arg cn "$server_cn" --arg ip "$server_ip" \
      --arg regionName "$region_name" --arg regionPf "$region_pf" \
      '{settings: $settings, cn: $cn, ip: $ip, regionName: $regionName,
        regionPf: $regionPf, conf: $conf}' >"$TUNNEL_FILE.tmp"
  ) && mv "$TUNNEL_FILE.tmp" "$TUNNEL_FILE"
}

# Brings the saved tunnel back up with its old key, which keeps the exit
# address. Discards it when PIA no longer accepts or routes for it.
reuse_tunnel() {
  [ -f "$TUNNEL_FILE" ] || return 1
  if [ "$(jq -c .settings "$TUNNEL_FILE" 2>/dev/null)" != "$(tunnel_settings)" ]; then
    rm -f "$TUNNEL_FILE"
    return 1
  fi
  server_cn=$(jq -r .cn "$TUNNEL_FILE")
  server_ip=$(jq -r .ip "$TUNNEL_FILE")
  region_name=$(jq -r .regionName "$TUNNEL_FILE")
  region_pf=$(jq -r .regionPf "$TUNNEL_FILE")
  (
    umask 077
    jq -r .conf "$TUNNEL_FILE" >"$PIA_CONF"
  ) || return 1
  # Port forwarding logs in when it needs a new signature.
  pia_token=""
  token_at=0

  write_status connecting "Reconnecting to $region_name with the saved key"
  if pia_up "$REUSE_HANDSHAKE_SECONDS" && tunnel_carries; then
    log "reusing the saved key on $region_name"
    return 0
  fi
  log "the saved key no longer works on $region_name; registering a new one"
  teardown_pia
  rm -f "$TUNNEL_FILE"
  return 1
}

tunnel_up() {
  connected_at=$(date +%s)
  if [ -z "$exit_ip" ] && ! measure_exit; then
    exit_retry_at=$((connected_at + EXIT_RETRY_SECONDS))
  fi
  printf '%s' "$server_cn" >"$SERVER_FILE"
  save_tunnel
  start_port_forward
  write_status connected "Connected to $region_name"
  log "connected to $region_name ($server_ip), exit ${exit_ip:-unknown}"
}

connect_pia() {
  local token entry cn rc

  # The first attempt after a start, or after a tunnel that ran for a while,
  # tries the saved key.
  if [ "$attempt" -eq 0 ] && reuse_tunnel; then
    tunnel_up
    return 0
  fi

  write_status connecting "Logging in to PIA"
  token=$(pia_login)
  rc=$?
  pia_token=$token
  token_at=$(date +%s)
  if [ "$rc" -eq 2 ]; then
    write_status error "No PIA login is saved. Run the Set PIA Login action."
    return 1
  elif [ "$rc" -ne 0 ]; then
    write_status error "PIA login failed. Check the username and password, or that PIA is reachable."
    return 1
  fi

  write_status connecting "Choosing a PIA server"
  entry=$(pick_server) || {
    write_status error "Could not load PIA's server list"
    return 1
  }
  server_ip=${entry%% *}
  entry=${entry#* }
  cn=${entry%% *}
  server_cn=$cn
  entry=${entry#* }
  region_pf=${entry%% *}
  region_name=${entry#* }

  write_status connecting "Registering a key with $region_name"
  register_key "$server_ip" "$cn" "$token" || {
    write_status error "PIA did not accept the key from $region_name"
    return 1
  }

  pia_up 30
  case $? in
  0)
    tunnel_up
    return 0
    ;;
  2) write_status error "Could not bring up the PIA tunnel" ;;
  *) write_status error "No handshake from $region_name" ;;
  esac
  return 1
}

monitor_pia() {
  # Returns when the tunnel needs to be rebuilt.
  while [ "$stopping" -eq 0 ]; do
    sleep_interruptible "$POLL_SECONDS"
    local now last
    now=$(date +%s)
    if ! wg show pia >/dev/null 2>&1; then
      log "pia interface disappeared"
      return 1
    fi
    last=$(wg show pia latest-handshakes | awk '{print $2}' | head -1)
    if [ "$((now - connected_at))" -gt "$GRACE_SECONDS" ] &&
      { [ -z "${last:-}" ] || [ "$((now - last))" -gt "$STALE_SECONDS" ]; }; then
      log "no handshake for ${STALE_SECONDS}s"
      return 1
    fi
    if [ -z "$exit_ip" ] && [ "$now" -ge "$exit_retry_at" ]; then
      if measure_exit; then
        write_status connected "Connected to $region_name"
      else
        exit_retry_at=$((now + EXIT_RETRY_SECONDS))
      fi
    fi
    keep_port_forward
  done
  return 0
}

# --- Main --------------------------------------------------------------------

trap cleanup INT TERM

write_status starting "Starting"
setup_firewall

if ! wg-quick up "$SERVER_CONF"; then
  write_status error "Could not bring up the relay server (wg0)"
  exit 1
fi

while [ "$stopping" -eq 0 ]; do
  if connect_pia; then
    # monitor_pia returns only when the tunnel failed or the service is
    # stopping. The next attempt tries the saved key ($TUNNEL_FILE), then a
    # new key on the same server ($SERVER_FILE); if that fails too, later
    # attempts move on through the list.
    # A tunnel that failed within ten minutes counts against its server, so
    # one that keeps dropping is not retried forever.
    attempt=0
    monitor_pia || true
    [ "$(($(date +%s) - connected_at))" -lt 600 ] && attempt=1
    teardown_pia
  else
    teardown_pia
    attempt=$((attempt + 1))
    backoff=$((attempt * 5))
    [ "$backoff" -gt 60 ] && backoff=60
    sleep_interruptible "$backoff"
  fi
done
