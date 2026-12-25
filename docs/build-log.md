# Build-Log

## Step 3: Kernel-UI
- Was: Heute, Woche, Bearbeiten, Einstellungen mit Export, Rückgängig-Leiste, Seed aus `KEVIN.md`.
- Nicht gebaut: Plugins an/aus (Step 5), Voice-URL und Token (Step 6), Export-Paket.

## Step 2: Kernel-Daten
- Was: Schema v1, `Entry`, `Day` (Wien, sicher bei Zeitumstellung), `EntryActions` mit Changelog und Rückgängig, einzelne Serientage auslassen und verschieben.
- Nicht gebaut: Event-Bus (Step 5), Seed und Export (Step 3), `uuid`-Paket.

## Step 1: Gerüst
- Was: Flutter-App (nur Android), Voice-Server mit Token-Prüfung auf `127.0.0.1`, strenge Lints, erste Tests.
- Nicht gebaut: `/stt` und `/tts` (Step 6), Theme und Ansichten (Step 3), Pakete auf Vorrat.

## Step 0: Setup-Check
- Was: `scripts/setup-check.sh`, `STATUS.md`.
- Nicht gebaut: automatische Installation fehlender Werkzeuge.

## Specs ins Repo
- Was: `SPEC.md`, `KEVIN.md` mit drei Ergänzungen (siehe `decisions.md`), `.gitignore`.
- Nicht gebaut: noch kein Code.
