<p align="center"><img src="icona.png" width="128" alt="Icona Logi Battery"></p>

# Logi Battery

App per la barra dei menu di macOS, con widget, che mostra la percentuale di batteria di mouse e tastiere Logitech (MX Master, MX Anywhere, MX Keys…).

- **Barra dei menu**: icona e percentuale del dispositivo più scarico.
- **Menu**: tutti i dispositivi, dal più scarico al più carico, con il tipo di collegamento (**Bolt**, **Unifying** o **Bluetooth**), lo stato di ricarica e l'ultimo valore noto dei dispositivi spenti.
- **Widget** piccolo e medio per la scrivania e il Centro Notifiche.
- **Aggiornamenti automatici** dalle Release di GitHub.

Non serve Logi Options+: l'app parla direttamente con i dispositivi tramite il protocollo HID++ 2.0 (feature `0x1004` Unified Battery, `0x1000` Battery Status, `0x1001` Battery Voltage).

## Installazione

1. Scarica [**LogiBattery.zip**](https://github.com/alecensi82/LogiBattery/releases/latest/download/LogiBattery.zip) (sempre l'ultima versione) oppure vai alla pagina [Releases](https://github.com/alecensi82/LogiBattery/releases/latest).
2. Estrai lo zip e trascina **LogiBattery.app** in **Applicazioni**.
3. Aprila: compare nella barra dei menu in alto. Nel menu attiva **Apri al login**.
4. Per il widget: clic destro sulla scrivania → **Modifica widget** → cerca "Batterie Logitech".

Requisiti: macOS 14 Sonoma o successivo.

## Dispositivi supportati

Tutti i dispositivi Logitech HID++ 2.0 collegati tramite:

| Collegamento | Note |
|---|---|
| Ricevitore Logi Bolt | |
| Ricevitore Unifying | |
| Bluetooth / Bluetooth LE | |

I dispositivi in standby vengono svegliati e letti in pochi secondi. Se un dispositivo è spento, resta in elenco con l'ultima percentuale letta.

## Compilare dal codice

Servono Xcode 16+ e [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
./build.sh                    # compila, installa in /Applications e riavvia (uso locale)
Scripts/release.sh --publish  # Developer ID + notarizzazione + release GitHub
```

La versione si cambia in `project.yml` (`MARKETING_VERSION`). Il team di firma e l'App Group (`9F246H82T6.it.censi.LogiBattery`) sono in `project.yml`: se compili con un altro account Apple Developer cambia `DEVELOPMENT_TEAM` e l'identificativo dell'App Group (anche in `Sources/Shared/Snapshot.swift`).

## Struttura

```
Sources/
  App/        app per la barra dei menu, crediti, aggiornamenti
  Widget/     widget WidgetKit
  Shared/     lettura batteria HID++ e dati condivisi (App Group)
Resources/    icona (Assets.xcassets), Info.plist, entitlements
Scripts/      release.sh (firma, notarizzazione, pubblicazione), make-icon.swift
build.sh      build locale
icona.png     icona 1024 px
```

In locale, non nel repository: `Release/` (zip notarizzati di ogni versione) e `Backup/` (sorgenti di ogni versione), creati da `Scripts/release.sh`.

## Licenza

MIT

## Crediti

Ideata e realizzata da **Alessandro Censi** — [alessandrocensi.it](https://www.alessandrocensi.it)
