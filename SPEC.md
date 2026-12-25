# miniclaw – Spec v2 (Kernel + Plugins)

Modulare Daily-Assistant-App. Kleiner Kernel, alles andere sind Plugins. Erst nur für Kevins Samsung Galaxy Note 8 (Android 9). Später verkaufbar: Plugins einzeln freischalten.

Startdaten (Wochenplan, Training) stehen in `KEVIN.md`.

---

## 1. Prinzipien

- Der Kernel kennt kein Plugin beim Namen. Plugins sprechen nur über die Kernel-API.
- Plugins sind fest in die App eingebaut und werden aktiviert, nicht nachgeladen. Flutter kompiliert AOT und kann keinen Code nachladen, und Nachladen am Store vorbei kann zum Bann führen. An/aus in den Einstellungen, später Freischaltung per Kauf.
- Daten liegen am Gerät, kein Pflicht-Server.
- Die Plugin-API wächst nur, wenn ein echtes Plugin etwas braucht. Nichts auf Vorrat.
- Später für LLM-Plugins: Freitext geht nie an Claude.

---

## 2. Kernel (Phase 1)

- **Einträge:** Termin oder Aufgabe, einmalig oder als Serie (Wochentage), mit Uhrzeit oder nur Tagesabschnitt (morgen, mittag, nachmittag, abend). Abhaken, Rückgängig.
- **Ansichten:** Heute, Woche, Eintrag anlegen/bearbeiten, Einstellungen (Plugins an/aus, Voice-Server-URL und Token, Datenbank exportieren).
- **Erinnerungen:** lokale Benachrichtigungen, exakt geplant, Knöpfe "Erledigt" und "10 min später", nach Neustart neu geplant.
- **Voice rein:** Mikro-Knopf, Aufnahme, Sprache zu Text, Befehls-Parser, Aktion, Toast mit Rückgängig.
- **Voice raus:** liest die Bestätigung vor ("Eingetragen: Zahnarzt, Dienstag 14 Uhr"), Knopf "Heute vorlesen".
- **Plugin-Registry und Event-Bus.**

---

## 3. Plugin-API v1

```dart
abstract class MiniclawPlugin {
  String get id;            // z. B. "training"
  String get name;
  int get version;

  List<Migration> migrations();                        // eigene Tabellen, Präfix p_<id>_
  Widget? buildTab(PluginContext ctx);                 // optional eigener Tab
  List<CompletionField> completionFields(Entry e);     // Felder beim Abhaken
  List<VoicePattern> voicePatterns();                  // eigene Sprachbefehle
  Future<void> onEvent(KernelEvent event, PluginContext ctx);
}
```

`PluginContext` gibt dem Plugin nur:

- `entries`: lesen, anlegen, abhaken. Quelle ist automatisch die Plugin-ID.
- `db`: nur die eigenen Tabellen (Präfix `p_<id>_`).
- `notify()`, `speak()`
- `settings`: eigener Schlüsselraum.

Events: `entryCreated`, `entryCompleted`, `entryUncompleted`, `dayStarted`.

Ein Plugin kommt nicht an Tabellen anderer Plugins.

---

## 4. Datenmodell Kernel

```
entry
  id            uuid
  title         text
  tag           text (frei, z. B. "haushalt", "training")
  kind          task | termin
  date          YYYY-MM-DD, nur bei einmaligen Einträgen
  weekdays      Liste 1-7 (Mo=1), nur bei Serien
  time          HH:MM oder null
  slot          morgen | mittag | nachmittag | abend | null
  durationMin   int oder null
  remindMin     int oder null
  pluginRef     optional: { pluginId, key }   // z. B. Gym-Eintrag -> Training-Plugin
  note          text
  source        tipp | voice | seed | <pluginId>
  createdAt, updatedAt, deletedAt (Soft Delete)

entry_exception id, entryId, day, movedTo (YYYY-MM-DD oder null = fällt aus)
                // nur Serien: einzelnen Tag auslassen oder verschieben
completion      id, entryId, day, doneAt, value JSON (von Plugin-Feldern), source
changelog       id, table, rowId, before JSON, after JSON, at, source
plugin_state    pluginId, enabled, schemaVersion
```

- Rückgängig = letzten Changelog-Eintrag zurückspielen.
- Alle Zeiten in `Europe/Vienna`.

**Aktionen** (eine Schicht, UI, Voice und Plugins rufen nur diese auf): `createEntry`, `updateEntry`, `deleteEntry` (soft), `completeEntry`, `uncompleteEntry`, `skipOccurrence`, `moveOccurrence`, `undoLast`. Jede Aktion schreibt den Changelog und feuert das passende Event. Löschen und Serien ändern brauchen eine Bestätigung in der UI.

---

## 5. Voice

Kernel-Interfaces, austauschbar:

```dart
abstract class SpeechToText { Future<String> transcribe(Uint8List wav); }
abstract class TextToSpeech { Future<Uint8List> synthesize(String text); }
```

**v1-Implementierung `LaptopVoice`:** HTTPS über Tailscale an den Voice-Server auf Kevins Laptop.

**Voice-Server** (`/voice-server`, Dart, `dart:io`, kein Framework):

- `POST /stt`: WAV 16 kHz mono rein, `{ text }` raus. Ruft `whisper-cli` mit Whisper Large v3 Turbo German (ggml), Sprache fest auf `de`.
- `POST /tts`: `{ text }` rein, WAV raus. Ruft Piper mit `de_DE-thorsten-medium`.
- Bearer-Token, bindet nur `127.0.0.1`, nach außen über `tailscale serve`.
- Pfade zu Binaries und Modellen aus `.env`.

Server nicht erreichbar: Mikro-Knopf grau mit Hinweis, der Rest der App funktioniert normal.

**Befehls-Parser** (im Kernel, regelbasiert, kein LLM). Muss mindestens verstehen:

- "Zahnarzt am 3. Jänner um 14 Uhr"
- "morgen um 8 Müll rausbringen"
- "erinner mich in 20 Minuten an die Wäsche"
- "jeden Dienstag um 20 Uhr Gym"
- "Küche erledigt"

Was er nicht sicher versteht: Formular öffnen, mit dem erkannten Text vorausgefüllt. Plugins können eigene Muster registrieren. Tests mit allen Beispielsätzen.

---

## 6. Erstes Plugin: Training

Beweist, dass die API trägt.

- Eigener Tab: Plan für Di, Do, Sa aus `KEVIN.md`, darunter Verlauf pro Übung (letzte Werte als Tabelle).
- Gym-Einträge haben `pluginRef = { training, <tag> }`. Beim Abhaken: pro Übung kg und Wiederholungen des letzten Satzes, dazu Cardio in Minuten und Intensität 1-10. Alles optional.
- Sprachbefehl: "Training Bankdrücken 3 mal 8 mit 60".
- Eigene Tabellen `p_training_*`.

---

## 7. Technik

- Flutter stable, Dart mit Null Safety, OOP, strenge Lints.
- Android: `minSdk` höchstens 28, Ziel-SDK nach aktueller Flutter-Vorgabe.
- SQLite am Gerät.
- Pakete nach aktueller Doku wählen, so wenige wie möglich, jedes mit einem Satz Begründung in `docs/decisions.md`. Gebraucht werden mindestens: SQLite, lokale Benachrichtigungen mit exakter Planung, Audioaufnahme, Audiowiedergabe, sichere Speicherung des Tokens.
- Look: dunkel, eckig, keine Schatten, keine Animationen. Farben:

```
bg #0b0b0d   flaeche #141418   text #e6e6ea   textSoft #8a8a94
accent #4d8dff   done #3ddc97   waiting #f5a524   error #ff5d5d   line #2a2a30
Schrift: JetBrains Mono
```

- Schrift mindestens 15, Tippflächen mindestens 44 hoch (logische Pixel).

---

## 8. Repo

```
/app             Flutter-App
  lib/kernel/    Daten, Aktionen, Erinnerungen, Voice, Parser, Registry, UI
  lib/plugins/training/
/voice-server    Dart-Server für STT und TTS
/seed            seed.json aus KEVIN.md
/scripts         setup-check.sh, gen-token.sh
/docs            decisions.md, errors.md, build-log.md
STATUS.md
README.md        inkl. Morgen-Check
```

---

## 9. Arbeitsregeln für Claude Code (unbeaufsichtigt)

- `workmode` an: YAGNI, ein Commit pro Step, kein Push, `docs/` wächst mit.
- Nach jedem Step `STATUS.md`: Step, Commit-Hash, was getestet wurde (mit Ausgabe), was offen ist.
- Ein Problem höchstens 3 Anläufe, dann `docs/errors.md`. Blockiert es nicht, weiter. Sonst stoppen und in `STATUS.md` schreiben, was Kevin tun muss.
- Endet die Session durch ein Limit, liest die nächste zuerst `STATUS.md`.
- Vor jedem Step aktuelle Doku der Pakete prüfen.
- Nichts global installieren, kein `sudo`. Außerhalb des Repos nur `adb` aufs Handy.
- Keine Secrets im Repo, `.env` in `.gitignore`.

---

## 10. Steps für die Nacht

**Step 0: Setup-Check.** `flutter doctor`, `adb devices` (Handy als `device`), `whisper-cli` und Modell, `piper` und Stimme. Fehlen Flutter, Android SDK oder `adb`: stoppen. Fehlen nur die Voice-Werkzeuge: weiter, Voice-Server bekommt einen Test-Modus mit festen Antworten, Hinweis in `STATUS.md`.

**Step 1: Gerüst.** Flutter-App, Voice-Server, Lints, Tests, `.gitignore`, `docs/`.

**Step 2: Kernel-Daten.** Schema, Aktionen, Changelog. Tests: Rückgängig, Serien nach Wochentag, einzelnen Serientag auslassen und verschieben, Soft Delete, Sommerzeit-Wechsel im März und Oktober.

**Step 3: Kernel-UI.** Heute, Woche, Bearbeiten, Einstellungen mit Export. Kevins Serien aus `KEVIN.md` als Seed (das sind Kernel-Einträge, keine Plugin-Daten). Punkte stehen nur in `seed.json` für das spätere Plugin, der Kernel ignoriert sie. Rezepte kommen nicht in den Seed.

**Step 4: Erinnerungen.** Planen, Knöpfe, Neustart. Test: Erinnerung in 2 min planen, mit `adb shell dumpsys alarm` prüfen, `adb reboot`, nach dem Hochfahren erneut prüfen. Ergebnis in `STATUS.md`.

**Step 5: Plugin-API und Training.** Registry, Event-Bus, `PluginContext`, Training-Plugin. Test: Plugin aus, Gym-Eintrag lässt sich trotzdem normal abhaken.

**Step 6: Voice.** Voice-Server, `LaptopVoice`, Parser mit allen Beispielsätzen, Vorlesen der Bestätigung.

**Step 7: APK.** Debug-APK bauen, `adb install -r`, starten, `adb logcat` auf Fehler prüfen. README mit Morgen-Check.

---

## 11. Später, alles als Plugins

- **Backup und Sync zum Laptop.** Als erstes nach Phase 1, weil die Daten bis dahin nur am Handy liegen und das Note 8 keine Sicherheitsupdates mehr bekommt. Bis dahin: Export in den Einstellungen.
- Punkte und Free Day
- Essen: Rezepte, Woche A/B, Einkaufsliste
- Kiddo
- Stats
- WhatsApp `/kalender` von Kevins Frau
- Wecker
- LLM-Harness (Claude über Max-Login, lokales Modell über llama-Router `:8090`)
- Voice direkt am Gerät
- Desktop-Version (Flutter Linux)

---

## 12. Vor dem Start (macht Kevin selbst)

1. Flutter SDK und Android SDK installiert, Lizenzen selbst bestätigt, `flutter doctor` ohne Fehler für Android.
2. Handy: Entwickleroptionen, USB-Debugging, per Kabel am Ladegerät. `adb devices` zeigt `device`, am Handy "Immer erlauben" bestätigt.
3. Tailscale auf Laptop und Handy.
4. whisper.cpp gebaut, Modell Whisper Large v3 Turbo German (ggml) geladen. Piper mit `de_DE-thorsten-medium`. Pfade in `.env` im Voice-Server-Ordner.
5. Neuer Ordner mit `SPEC.md` und `KEVIN.md`, `git init`, Claude Code starten:

```
Lies SPEC.md und KEVIN.md. Arbeite Abschnitt 10 Step für Step ab, nach den Regeln aus Abschnitt 9.
Starte mit Step 0. Halte STATUS.md nach jedem Step aktuell.
```

## 13. Morgen-Check

1. `STATUS.md` lesen.
2. Voice-Server starten, `tailscale serve` für seinen Port einrichten.
3. In der App: Voice-URL und Token eintragen.
4. Samsung-Akku: Einstellungen, Gerätewartung, Akku, App-Energieverwaltung. "Nicht verwendete Apps in Standby" aus, miniclaw und Tailscale zu den Apps, die nie schlafen.
5. Test-Erinnerung in 2 min, Handy sperren, warten.
6. "Morgen um 8 Müll rausbringen" einsprechen, prüfen, ob es richtig drinsteht.
