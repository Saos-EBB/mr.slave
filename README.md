# miniclaw

Tages-App für Android: Termine, Aufgaben, Serien, Erinnerungen und Sprache. Kleiner Kernel, alles andere sind Plugins. Die Daten liegen nur am Handy.

- [`SPEC.md`](SPEC.md): was gebaut wird
- [`STATUS.md`](STATUS.md): Stand, Tests, Offenes
- [`docs/architecture.md`](docs/architecture.md), [`docs/decisions.md`](docs/decisions.md): Aufbau und Gründe

## Bauen

Flutter liegt in `~/flutter`, `adb` in `~/Android/Sdk/platform-tools`.

```bash
export PATH="$HOME/flutter/bin:$HOME/Android/Sdk/platform-tools:$PATH"
scripts/setup-check.sh
cd app
flutter analyze && flutter test
flutter build apk --debug --target-platform android-arm64
../scripts/install.sh
```

## Voice-Server

```bash
cd voice-server
cp .env.example .env      # nur beim ersten Mal, Token aus ../scripts/gen-token.sh
dart pub get
dart run bin/voice_server.dart
```

Er lauscht nur auf `127.0.0.1:8095`. Nach außen, nur ins eigene Tailnet:

```bash
tailscale serve --bg 8095
```

`VOICE_TEST=1` in `.env` liefert feste Antworten für alles, was noch nicht eingetragen ist.

## Sprachbefehle

- "Zahnarzt am 3. Jänner um 14 Uhr"
- "morgen um 8 Müll rausbringen"
- "erinner mich in 20 Minuten an die Wäsche"
- "jeden Dienstag um 20 Uhr Gym"
- "Küche erledigt"
- "Training Bankdrücken 3 mal 8 mit 60"

Was nicht eindeutig ist, öffnet das Formular mit dem erkannten Text.

## Widget

In der App unter Einstellungen auf "Widget hinzufügen". Oder am Startbildschirm lange auf eine freie Stelle drücken, Widgets, miniclaw.

## Morgen-Check

1. [`STATUS.md`](STATUS.md) lesen. Handy anstecken, `scripts/install.sh`, dann das Widget hinzufügen und testen.
2. Whisper: whisper.cpp bauen, Modell laden, `WHISPER_BIN` und `WHISPER_MODEL` in `voice-server/.env` eintragen, `VOICE_TEST=0` setzen. Piper ist schon eingetragen.
3. Tailscale auf Laptop und Handy einrichten, Voice-Server starten, `tailscale serve --bg 8095`.
4. In der App unter Einstellungen die Adresse (`https://<laptop>.<tailnet>.ts.net`) eintragen. Dort steht noch `http://127.0.0.1:8095` vom Test, das Token stimmt schon.
5. Samsung-Akku: Einstellungen, Gerätewartung, Akku, App-Energieverwaltung. "Nicht verwendete Apps in Standby" aus, miniclaw und Tailscale zu den Apps, die nie schlafen.
6. Neustart-Test aus [Issue #1](https://github.com/Saos-EBB/mr.slave/issues/1).
7. Medienlautstärke am Handy aufdrehen, "Morgen um 8 Müll rausbringen" einsprechen und prüfen, ob es richtig drinsteht.
