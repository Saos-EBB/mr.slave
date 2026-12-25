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
