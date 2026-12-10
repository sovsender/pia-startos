export const DEFAULT_LANG = 'en_US'

const dict = {
  // main.ts
  'Set your PIA login before starting the relay.': 0,
  'The relay is not set up yet. Start the service once and try again.': 1,
  'PIA Tunnel': 2,
  'The PIA tunnel is up': 3,
  'The PIA tunnel is not up': 4,
  // actions/chooseRegion.ts
  Region: 5,
  'Changing the region restarts the connection for a few seconds.': 6,
  'Automatic (fastest)': 7,
  'Could not load the PIA region list. Try again in a moment.': 8,
  'Choose Region': 9,
  'Pick the PIA location the relay connects to, or let it choose the fastest one.': 10,
  Setup: 11,
  // actions/showGatewayConfig.ts
  'Show Gateway Config': 12,
  'The WireGuard config to import under System → Gateways. Import it once; it does not expire.': 13,
  'This config contains a private key. Only copy or download it to import it into StartOS.': 14,
  'Gateway Config': 15,
  'Import this under System → Gateways, then choose that gateway on the Outbound Traffic tab of each service you want to send through PIA.': 16,
  'Gateway config': 17,
  // actions/setLogin.ts
  'PIA username': 18,
  'Your PIA account username, for example p1234567.': 19,
  'PIA password': 20,
  'Your PIA account password. It is stored in this service’s data and included in its backups.': 21,
  'Set PIA Login': 22,
  'Save the username and password of your PIA account. The relay uses them to renew its connection automatically.': 23,
  'Replaces the saved PIA login and restarts the connection.': 24,
  // actions/viewStatus.ts
  'Not available yet': 25,
  'View Status': 26,
  'Show whether the relay is connected to PIA, the public address services appear from, which server it uses and since when.': 27,
  Information: 28,
  'The relay has not reported a status yet. Start the service and try again.': 29,
  'PIA Status': 30,
  Status: 31,
  Server: 32,
  'Connected since': 33,
  // interfaces.ts
  'Relay Endpoint': 35,
  'Receives the connection from your StartOS gateway. Do not enable a public address for it.': 36,
  // init/watchSetup.ts
  'Enter your PIA username and password.': 37,
  // actions/setPortForwarding.ts, showGatewayConfig.ts, viewStatus.ts, chooseRegion.ts, main.ts
  'Port forwarding': 38,
  'Ask PIA for a forwarded port and pass incoming connections on it to your server, so a service behind the gateway can accept peers. PIA offers this only in some regions, never in the United States; Automatic then picks only regions that offer it. After turning it on, run Show Gateway Config and add the gateway in StartOS with the new config. A gateway already in StartOS must be removed and added again; Update config does not make it accept incoming connections.': 39,
  'Set Port Forwarding': 40,
  'Turn PIA port forwarding on or off. Changing it restarts the connection for a few seconds.': 41,
  'Port forwarding is on, so this config marks the gateway as accepting inbound connections. StartOS reads that only when a gateway is added, so Update config is not enough: if this gateway is already in StartOS, remove it under System → Gateways (More → Remove) and add it again with this config; otherwise add it there. Then choose the gateway on the Outbound Traffic tab of each service you want to send through PIA.': 42,
  'Forwarded port': 43,
  'Port forwarding is off': 44,
  'Port valid until': 45,
  'no port forwarding': 46,
  'The PIA tunnel is up. Forwarded port: ${port}': 47,
  'Exit address': 48,
  'The address services using the relay gateway appear to come from.': 49,
  'The PIA server the relay connects to. Services do not appear to come from this address.': 50,
} as const

/**
 * Plumbing. DO NOT EDIT.
 */
export type I18nKey = keyof typeof dict
export type LangDict = Record<(typeof dict)[I18nKey], string>
export default dict
