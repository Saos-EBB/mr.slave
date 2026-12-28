# miniclaw

> Tages-App fürs Android-Handy: Termine, Aufgaben, Serien, Erinnerungen und Training, bedienbar per Sprache. Gebaut für ein Samsung Note 8. Die Daten liegen am Handy, Sprache und KI laufen am eigenen Laptop.

## Was es kann

| Du sagst | Es passiert |
|---|---|
| "Zahnarzt am 3. Jänner um 14 Uhr" | wird eingetragen |
| "Verschieb Zahnarzt auf Dienstag um 9 Uhr" | wird geändert, mit Rückgängig |
| "Training Bankdrücken 3 mal 8 mit 60" | landet im Trainings-Tab |
| "Ruf Mama an", "Lies WhatsApp vor", "Timer 10 Minuten" | macht das Handy |
| "Morgen um 8 Zahnarzt, dann ruf Mama an" | [mehrere Aufgaben](docs/bedienung.md#mehrere-aufgaben-auf-einmal) auf einmal |
| "Mach mir einen Bericht", "Was ist los?" | [Bericht](docs/bedienung.md#bericht): Termine, was zu tun ist, neue Chats und Mails |
| "Mach mir einen Bericht über die Sprachnachrichten" | WhatsApp-Sprachnachrichten als Text, zusammengefasst |
| "Was hab ich verpasst?" | fasst neue [Chats und Mails](docs/bedienung.md#chats-und-mails-zusammenfassen) zusammen |
| "Claude, schau in saosgone, was offen ist" | wird nach deinem OK ein [Auftrag an Claude Code](docs/bedienung.md#aufträge-an-claude) am Laptop |
| "Stimme nur mit Kopfhörer" | Antworten [vorlesen](docs/bedienung.md#stimme-und-unklares): an, nur mit Kopfhörer oder aus |
| "Starte den Jobbot", "Such neue Jobs" | startet nach deinem OK einen [festen Befehl](docs/bedienung.md#feste-befehle) am Laptop |
| "Falsch verstanden" antippen | [Glossar](docs/bedienung.md#falsch-verstanden) merkt sich den Verhörer |
| "Was steht morgen an?" | beantwortet die KI am Laptop |
| "./todo Milch kaufen" (deine Frau, per WhatsApp) | steht auf deiner [Liste](docs/bedienung.md#liste-per-whatsapp) |

Alle Befehle: [Bedienung](docs/bedienung.md#sprachbefehle). Dazu ein [Monatskalender](docs/bedienung.md#kalender), ein [Widget](docs/bedienung.md#widget) und [Pläne als JSON](docs/bedienung.md#plan-als-json).

## Loslegen

```bash
export PATH="$HOME/flutter/bin:$HOME/Android/Sdk/platform-tools:$PATH"
scripts/setup-check.sh
cd app && flutter test
flutter build apk --release --target-platform android-arm64
../scripts/install.sh      # Handy per USB
```

Die App läuft auch ohne Laptop, nur ohne Sprache. Voice-Server, Whisper, Tailscale, KI-Modell und Bixby-Taste: [Einrichtung](docs/einrichtung.md).

## Am Desktop

Dieselbe App als Fenster am Laptop, synchron mit dem Handy. `scripts/build-desktop.sh` baut sie in einem Container, `scripts/desktop.sh` startet sie.

- **[Befehle tippen](docs/bedienung.md#am-desktop):** "schreib Mama ich komme um 8" zeigt Name, Nummer und Text. Nach deinem OK sendet oder wählt das Handy sofort. Ist es gesperrt, wartet die Nachricht aufs Entsperren.
- **[Chats](docs/bedienung.md#chats-am-desktop):** ausgewählte WhatsApp-Chats mit Zusammenfassung, Sprachnachrichten als Kurztext und Meldungen. Welche und wie, steht in `voice-server/chats.md` ([Vorlage](voice-server/chats.example.md)).

## Aufbau

```
Handy: App  ── Tailscale ──>  Laptop: Voice-Server ──> Whisper  (Sprache zu Text)
                                                   ──> Gemma    (Fragen)
                                                   ──> Piper    (Vorlesen)
                                                   ──> Claude Code (Aufträge)
                                                   <──> Desktop-App (Befehle ans Handy)
```

| Teil | Was es macht | Details |
|---|---|---|
| [`app/lib/kernel/`](app/lib/kernel) | Einträge, Erinnerungen, Oberfläche, Sprachbefehle | [Architektur](docs/architecture.md) |
| [`app/lib/plugins/`](app/lib/plugins) | Module, einzeln abschaltbar: Training, Handy, Musik, Nachrichten, Glossar, Claude, Befehle, Bericht, Chats (nur Desktop) | [Architektur](docs/architecture.md) |
| [`voice-server/`](voice-server) | Verbindet Handy, Desktop, Whisper, Gemma, Piper und Claude Code, speichert die Chats für den Desktop | [Einrichtung](docs/einrichtung.md#voice-server) |
| [`app/lib/kernel/remote/`](app/lib/kernel/remote) | Verbindung zwischen Desktop und Handy | [Architektur](docs/architecture.md#desktop) |
| [`scripts/`](scripts) | Setup prüfen, App bauen und installieren, Desktop starten, Token erzeugen | |

## ⚠ Besonderheiten

- **Nichts geht ungefragt raus:** Am Handy werden Anruf und WhatsApp nur vorbereitet, den letzten Tipp machst du. Am Desktop genügt dein OK, dann sendet das Handy sofort. [Warum](docs/decisions.md)
- **Alles bleibt auf eigenen Geräten:** Aufnahmen, Fragen, Termine und Nachrichten zum Zusammenfassen gehen nur an den eigenen Laptop. Ausnahme: Aufträge an Claude, und die erst nach "Starten".
- **Claude arbeitet nie im Projekt selbst,** sondern in einer Kopie auf einem eigenen Zweig. Unfertiges sieht er nicht, zusammenführen musst du. [Mehr](docs/bedienung.md#aufträge-an-claude)
- **Feste Befehle laufen dagegen im echten Projekt,** ohne Claude. Es geht nur, was am Laptop in [`commands.json`](docs/einrichtung.md#feste-befehle) steht.
- **Die KI hat kein Internet, kein Gedächtnis und verrechnet sich:** Im Test war 17 mal 23 falsch.
- **Bixby-Taste:** Geht nur mit deaktiviertem Bixby und dem Recht, das Systemprotokoll zu lesen. [Einrichten und rückgängig machen](docs/einrichtung.md#bixby-taste)
- **Chats und Mails:** Vorlesen, Zusammenfassen und "./todo" sehen nur, was als Benachrichtigung am Handy ankommt. Sprachnachrichten schreibt der Laptop auf, den Absender erkennt miniclaw an Länge und Uhrzeit.
- **miniclaw darf den Bildschirm von WhatsApp lesen,** damit es nach deinem OK am Desktop auf Senden tippen kann. Das tut es nur, wenn genau der bestätigte Text im Feld steht.
- **Chats aus `chats.md` liegen lesbar am Laptop,** voreingestellt 90 Tage. Andere Chats speichert er nicht.
- **Bluetooth-Boxen und das Auto zählen als Kopfhörer,** Android unterscheidet das nicht.
- **Musik läuft immer über SAOS YT**, eine eigene App.
- **"Termine" sind die Einträge in miniclaw,** nicht der Samsung-Kalender.

## Wo steht was

- Stand, Tests, Offenes: [STATUS.md](STATUS.md)
- Was gebaut werden soll: [SPEC.md](SPEC.md)
- Entscheidungen und Gründe: [docs/decisions.md](docs/decisions.md)
- Verlauf Step für Step: [docs/build-log.md](docs/build-log.md)
- Bekannte Fehler: [docs/errors.md](docs/errors.md)
