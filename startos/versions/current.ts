import { IMPOSSIBLE, VersionInfo } from '@start9labs/start-sdk'

export const current = VersionInfo.of({
  version: '0.2.0:1',
  releaseNotes: {
    en_US:
      'New Set Port Forwarding action: the relay can ask PIA for a forwarded port and pass incoming connections on it to your server, so a service such as a torrent client can accept peers through PIA. View Status shows the port. Not available in United States regions. A relay gateway already in StartOS must be removed and added again with the new config to accept incoming connections; Update config is not enough.',
    es_ES:
      'Nueva acción Configurar reenvío de puertos: el relé puede pedir a PIA un puerto reenviado y pasar a tu servidor las conexiones entrantes en él, para que un servicio como un cliente de torrents acepte pares a través de PIA. Ver estado muestra el puerto. No disponible en regiones de Estados Unidos. Una puerta de enlace del relé que ya está en StartOS debe eliminarse y agregarse de nuevo con la nueva configuración para aceptar conexiones entrantes; Actualizar configuración no basta.',
    de_DE:
      'Neue Aktion Portweiterleitung festlegen: Das Relay kann bei PIA einen weitergeleiteten Port anfordern und eingehende Verbindungen darauf an Ihren Server weitergeben, damit ein Dienst wie ein Torrent-Client Peers über PIA annehmen kann. Status anzeigen zeigt den Port. In Regionen der USA nicht verfügbar. Ein Relay-Gateway, das bereits in StartOS ist, muss entfernt und mit der neuen Konfiguration neu hinzugefügt werden, um eingehende Verbindungen anzunehmen; Konfiguration aktualisieren reicht nicht.',
    pl_PL:
      'Nowa akcja Ustaw przekierowanie portu: przekaźnik może poprosić PIA o przekierowany port i przekazywać przychodzące na nim połączenia do serwera, aby usługa taka jak klient torrent mogła przyjmować peerów przez PIA. Zobacz stan pokazuje port. Niedostępne w regionach Stanów Zjednoczonych. Bramę przekaźnika, która jest już w StartOS, trzeba usunąć i dodać ponownie z nową konfiguracją, aby przyjmowała połączenia przychodzące; Zaktualizuj konfigurację nie wystarczy.',
    fr_FR:
      'Nouvelle action Définir la redirection de port : le relais peut demander à PIA un port redirigé et transmettre à votre serveur les connexions entrantes sur ce port, afin qu’un service comme un client torrent accepte des pairs via PIA. Voir l’état indique le port. Indisponible dans les régions des États-Unis. Une passerelle du relais déjà présente dans StartOS doit être supprimée puis ajoutée à nouveau avec la nouvelle configuration pour accepter les connexions entrantes ; Mettre à jour la configuration ne suffit pas.',
  },
  migrations: {
    up: async ({ effects }) => {},
    down: IMPOSSIBLE,
  },
})
