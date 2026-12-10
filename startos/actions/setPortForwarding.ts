import { store } from '../fileModels/store.json'
import { i18n } from '../i18n'
import { sdk } from '../sdk'
import { readStore } from './helpers'

const { InputSpec, Value } = sdk

const inputSpec = InputSpec.of({
  enabled: Value.toggle({
    name: i18n('Port forwarding'),
    description: i18n(
      'Ask PIA for a forwarded port and pass incoming connections on it to your server, so a service behind the gateway can accept peers. PIA offers this only in some regions, never in the United States; Automatic then picks only regions that offer it. After turning it on, run Show Gateway Config and add the gateway in StartOS with the new config. A gateway already in StartOS must be removed and added again; Update config does not make it accept incoming connections.',
    ),
    default: false,
  }),
})

export const setPortForwarding = sdk.Action.withInput(
  'set-port-forwarding',
  async () => ({
    name: i18n('Set Port Forwarding'),
    description: i18n(
      'Turn PIA port forwarding on or off. Changing it restarts the connection for a few seconds.',
    ),
    warning: null,
    allowedStatuses: 'any',
    group: i18n('Setup'),
    visibility: 'enabled',
  }),
  inputSpec,
  async () => ({ enabled: (await readStore()).portForwarding }),
  async ({ effects, input }) => {
    await store.merge(effects, { portForwarding: input.enabled })
  },
)
