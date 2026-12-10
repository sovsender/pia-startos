import { IMPOSSIBLE, VersionInfo } from '@start9labs/start-sdk'

export const current = VersionInfo.of({
  version: '0.2.3:0',
  releaseNotes: {
    en_US:
      'View Status now shows the Exit address: the public address services using the relay gateway appear from, which is the address to look for in StartOS and on trackers. The Server field, the PIA server the relay connects to, is a different address and now says so.',
    es_ES:
      'Ver estado ahora muestra la Dirección de salida: la dirección pública desde la que aparecen los servicios que usan la puerta de enlace del relé, que es la que hay que buscar en StartOS y en los trackers. El campo Servidor, el servidor de PIA al que se conecta el relé, es otra dirección y ahora lo indica.',
    de_DE:
      'Status anzeigen zeigt jetzt die Ausgangsadresse: die öffentliche Adresse, unter der Dienste über das Relay-Gateway erscheinen, also die Adresse, nach der man in StartOS und bei Trackern sucht. Das Feld Server, der PIA-Server, mit dem sich das Relay verbindet, ist eine andere Adresse und sagt das jetzt auch.',
    pl_PL:
      'Zobacz stan wyświetla teraz Adres wyjściowy: adres publiczny, pod którym widać usługi korzystające z bramy przekaźnika, czyli adres, którego należy szukać w StartOS i na trackerach. Pole Serwer, serwer PIA, z którym łączy się przekaźnik, to inny adres i teraz to zaznacza.',
    fr_FR:
      'Voir l’état indique désormais l’Adresse de sortie : l’adresse publique sous laquelle apparaissent les services qui utilisent la passerelle du relais, celle à chercher dans StartOS et chez les trackers. Le champ Serveur, le serveur PIA auquel le relais se connecte, est une autre adresse et le précise désormais.',
  },
  migrations: {
    up: async ({ effects }) => {},
    down: IMPOSSIBLE,
  },
})
