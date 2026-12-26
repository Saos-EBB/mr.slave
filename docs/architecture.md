# Architektur

```
UI, Voice, Plugins  ->  EntryActions  ->  SQLite (Eintrag + Changelog, eine Transaktion)
                             |
                             +-> PluginHost.dispatch(Event) -> aktive Plugins
                             +-> Listener: Ansichten laden neu, Reminders.sync
```

- `lib/kernel/actions.dart`: einzige Stelle, die Einträge ändert.
- `lib/kernel/reminder_plan.dart` rechnet, `reminders.dart` spricht mit Android.
- `lib/kernel/plugin/`: API, Registry, `PluginDb` (nur Tabellen `p_<id>_*`).
- `lib/plugins/`: Plugins. Nur `main.dart` kennt sie beim Namen.
- `lib/kernel/voice/synonyms.dart`: macht aus anderen Wörtern die Befehle, die Kernel und Plugins kennen. Plugins liefern ihre Liste über `spokenActions`.
- `lib/kernel/voice/sentences.dart`: teilt einen Satz in seine Aufgaben, `voice_commands.dart` führt sie nacheinander aus.
- `lib/plugins/glossary/`: bessert den Text von Whisper aus, bevor der Kernel ihn liest (`VoiceCorrector`). Ohne das Plugin läuft alles unverändert.
- `lib/kernel/device/`: Verbindung zu Android und Kontaktsuche, für die Module Handy, Musik und Nachrichten. In `main.dart` steht Nachrichten vor den anderen, weil in einer Nachricht auch "Timer" vorkommen darf.
- `voice-server/lib/jobs.dart`: Aufträge an Claude Code, gespeichert in `voice-server/jobs/` (nicht im Repo).
- `voice-server/lib/commands.dart`: feste Befehle aus `commands.json` (nicht im Repo). Sie laufen in derselben Warteschlange wie die Aufträge.
- `lib/plugins/claude/`: Aufträge an Claude Code. Spricht über `VoiceController.send` mit dem Laptop. Steht in `main.dart` vor Nachrichten, sonst wäre "Sag Claude ..." eine Nachricht.
- `lib/kernel/laptop/`: Aufträge am Laptop, für die Module Claude und Befehle.
- `lib/plugins/commands/`: feste Befehle. Steht in `main.dart` vor Claude, sonst wäre "Claude, starte den Jobbot" ein Auftrag.
- `lib/kernel/notices.dart`: Meldungen der Module, getrennt von den Erinnerungen.
- `lib/plugins/messages/voice_notes.dart`: findet die Tondatei zu einer Sprachnachricht. Der Voice-Server wandelt Ogg Opus mit `ffmpeg` in WAV um.
- `lib/plugins/report/`: baut den Bericht. Andere Module tragen über `MiniclawPlugin.report` bei, `main.dart` verbindet beides.
