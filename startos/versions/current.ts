import { IMPOSSIBLE, VersionInfo } from '@start9labs/start-sdk'

export const current = VersionInfo.of({
  version: '0.2.1:0',
  releaseNotes: {
    en_US:
      'The relay no longer rebuilds its PIA tunnel every 12 hours. It keeps one tunnel for as long as it works, so services using the gateway keep the same public address, which private trackers that register your address need. When the tunnel does fail, it reconnects to the same PIA server first. View Status no longer shows a next renewal.',
    es_ES:
      'El relé ya no reconstruye su túnel de PIA cada 12 horas. Mantiene un túnel mientras funcione, así que los servicios que usan la puerta de enlace conservan la misma dirección pública, que necesitan los trackers privados que registran tu dirección. Si el túnel falla, se reconecta primero al mismo servidor de PIA. Ver estado ya no muestra una próxima renovación.',
    de_DE:
      'Das Relay baut seinen PIA-Tunnel nicht mehr alle 12 Stunden neu auf. Es behält einen Tunnel, solange er funktioniert, sodass Dienste über das Gateway dieselbe öffentliche Adresse behalten, die private Tracker brauchen, die Ihre Adresse registrieren. Fällt der Tunnel aus, verbindet es sich zuerst wieder mit demselben PIA-Server. Status anzeigen zeigt keine nächste Erneuerung mehr.',
    pl_PL:
      'Przekaźnik nie odbudowuje już tunelu PIA co 12 godzin. Utrzymuje jeden tunel, dopóki działa, więc usługi korzystające z bramy zachowują ten sam adres publiczny, którego potrzebują prywatne trackery rejestrujące Twój adres. Gdy tunel przestanie działać, łączy się najpierw ponownie z tym samym serwerem PIA. Zobacz stan nie pokazuje już następnego odnowienia.',
    fr_FR:
      'Le relais ne reconstruit plus son tunnel PIA toutes les 12 heures. Il garde un même tunnel tant qu’il fonctionne, afin que les services qui utilisent la passerelle gardent la même adresse publique, dont ont besoin les trackers privés qui enregistrent votre adresse. Si le tunnel tombe, il se reconnecte d’abord au même serveur PIA. Voir l’état n’affiche plus de prochain renouvellement.',
  },
  migrations: {
    up: async ({ effects }) => {},
    down: IMPOSSIBLE,
  },
})
