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

## Desktop

```
Desktop-App ── /remote/* ──> Voice-Server <── fragt nach ── Handy (remoteMain)
  Spiegel der Datenbank        Briefkasten                   Datenbank, die gilt
```

- Dieselbe App und dieselben Module (`lib/modules.dart`), gestartet über `lib/main_desktop.dart`. `RemotePhone` ersetzt `Phone` und schickt jeden Aufruf ans Handy.
- `lib/kernel/remote/entry_ops.dart`: Änderungen wirken am Desktop sofort und gehen als Befehl ans Handy. Was noch nicht dort ist, liegt in `outbox.json` und überlebt einen Neustart.
- `lib/kernel/remote/snapshot.dart`: Das Handy schickt nach jeder Änderung den ganzen Stand. Der Desktop übernimmt ihn erst, wenn keine eigene Änderung mehr wartet.
- `lib/kernel/remote/receiver.dart`: die Seite am Handy. Merkt sich jede Befehls-ID vor dem Ausführen, damit nichts doppelt gesendet wird.
- `voice-server/lib/remote.dart`: Briefkasten im Speicher. Anrufe und Nachrichten verfallen nach 20 Sekunden, wenn das Handy sie nicht abholt.
- Am Handy hängt der Empfänger am Dienst der Bedienungshilfen (`RemoteEngine.kt`), läuft also auch ohne offene App. `WhatsAppSender.kt` tippt auf Senden.
- Chats: `lib/plugins/messages/chat_feed.dart` schickt am Handy neue WhatsApp-Nachrichten an den Voice-Server. `voice-server/lib/chats.dart` behält nur, was in `chats.md` steht (`chat_rules.dart`), fasst zusammen und meldet. Der Tab `lib/plugins/chats/` zeigt es am Desktop.
- App, Hintergrund und Empfänger sagen einander über `lib/kernel/isolates.dart`, dass sich etwas geändert hat.
