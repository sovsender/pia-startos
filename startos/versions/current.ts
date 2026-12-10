import { IMPOSSIBLE, VersionInfo } from '@start9labs/start-sdk'

export const current = VersionInfo.of({
  version: '0.2.2:0',
  releaseNotes: {
    en_US:
      'The relay now keeps its PIA key when it reconnects, after an update, a restart or a dropped tunnel, which keeps the same public address. Before, every reconnect registered a new key and could change the address, which private trackers then rejected and StartOS listed switched off. If PIA no longer accepts the old key, the relay registers a new one as before.',
    es_ES:
      'El relé ahora conserva su clave de PIA al reconectarse, tras una actualización, un reinicio o un túnel caído, lo que mantiene la misma dirección pública. Antes, cada reconexión registraba una clave nueva y podía cambiar la dirección, que los trackers privados rechazaban y StartOS mostraba desactivada. Si PIA ya no acepta la clave anterior, el relé registra una nueva como antes.',
    de_DE:
      'Das Relay behält jetzt seinen PIA-Schlüssel, wenn es sich neu verbindet, nach einem Update, einem Neustart oder einem abgebrochenen Tunnel, und behält so dieselbe öffentliche Adresse. Bisher registrierte jede neue Verbindung einen neuen Schlüssel und konnte die Adresse ändern, die private Tracker dann ablehnten und StartOS als ausgeschaltet anzeigte. Akzeptiert PIA den alten Schlüssel nicht mehr, registriert das Relay wie bisher einen neuen.',
    pl_PL:
      'Przekaźnik zachowuje teraz swój klucz PIA przy ponownym łączeniu, po aktualizacji, restarcie lub zerwaniu tunelu, dzięki czemu zachowuje ten sam adres publiczny. Wcześniej każde ponowne połączenie rejestrowało nowy klucz i mogło zmienić adres, który prywatne trackery wtedy odrzucały, a StartOS pokazywał jako wyłączony. Jeśli PIA nie przyjmuje już starego klucza, przekaźnik rejestruje nowy, jak dotąd.',
    fr_FR:
      'Le relais garde désormais sa clé PIA lorsqu’il se reconnecte, après une mise à jour, un redémarrage ou une coupure du tunnel, ce qui conserve la même adresse publique. Auparavant, chaque reconnexion enregistrait une nouvelle clé et pouvait changer l’adresse, que les trackers privés refusaient alors et que StartOS affichait désactivée. Si PIA n’accepte plus l’ancienne clé, le relais en enregistre une nouvelle, comme avant.',
  },
  migrations: {
    up: async ({ effects }) => {},
    down: IMPOSSIBLE,
  },
})
