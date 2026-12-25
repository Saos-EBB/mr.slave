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
flutter build apk --release --target-platform android-arm64
../scripts/install.sh
```

## Voice-Server

```bash
cd voice-server
cp .env.example .env      # nur beim ersten Mal, Token aus ../scripts/gen-token.sh
dart pub get
dart run bin/voice_server.dart
```

Er lauscht nur auf `127.0.0.1:8095`. Von unterwegs erreicht ihn das Handy über Tailscale, ohne root. `tailscale` und `tailscaled` aus dem [Linux-Paket](https://pkgs.tailscale.com/stable/#static) nach `voice-server/tailscale/` legen, dann beides als Dienst, der beim Anmelden startet:

```bash
mkdir -p voice-server/tailscale/state && chmod 700 voice-server/tailscale/state
systemctl --user enable --now "$PWD"/voice-server/systemd/miniclaw-{voice,tailscale}.service
ts="voice-server/tailscale/tailscale --socket=$XDG_RUNTIME_DIR/miniclaw-tailscaled.sock"
$ts up --hostname=miniclaw --accept-dns=false   # Link öffnen und anmelden
$ts serve --bg 8095                              # braucht MagicDNS und HTTPS im Tailnet
$ts serve status                                 # Adresse für die App
```

Neustart nach Änderungen: `systemctl --user restart miniclaw-voice`. Log: `journalctl --user -u miniclaw-voice`.

`VOICE_TEST=1` in `.env` liefert feste Antworten für alles, was noch nicht eingetragen ist.

### Whisper bauen

Liegt alles in `voice-server/whisper/` (nicht in Git). CMake und `glslc` kommen aus dem Android SDK.

```bash
mkdir -p voice-server/whisper && cd voice-server/whisper
cmake=$(ls ~/Android/Sdk/cmake/*/bin/cmake | tail -1)
glslc=$(ls ~/Android/Sdk/ndk/*/shader-tools/linux-x86_64/glslc | tail -1)
git clone --depth 1 -b v1.9.6 https://github.com/ggml-org/whisper.cpp src
for r in Vulkan-Headers SPIRV-Headers; do
  git clone --depth 1 https://github.com/KhronosGroup/$r
  $cmake -S $r -B $r/build -G Ninja -DCMAKE_MAKE_PROGRAM=$(which ninja) -DCMAKE_INSTALL_PREFIX=$PWD/prefix
  $cmake --install $r/build
done
$cmake -S src -B build-vulkan -G Ninja -DCMAKE_MAKE_PROGRAM=$(which ninja) -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_SHARED_LIBS=OFF -DGGML_VULKAN=ON -DCMAKE_PREFIX_PATH=$PWD/prefix \
  -DVulkan_INCLUDE_DIR=$PWD/prefix/include -DVulkan_LIBRARY=/usr/lib64/libvulkan.so.1 -DVulkan_GLSLC_EXECUTABLE=$glslc
$cmake --build build-vulkan --target whisper-cli
curl -LO https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo-q5_0.bin
```

Dann in `.env`: `WHISPER_BIN` auf `build-vulkan/bin/whisper-cli`, `WHISPER_MODEL` auf die `.bin`, beide als voller Pfad.

### Sprachmodell für Fragen

```
mkdir -p voice-server/llm && cd voice-server/llm
curl -L -O https://huggingface.co/google/gemma-4-E4B-it-qat-q4_0-gguf/resolve/main/gemma-4-E4B_q4_0-it.gguf
systemctl --user enable --now ~/dev/mr.slave/voice-server/systemd/miniclaw-llm.service
```

Braucht `llama-server` unter `~/.local/opt/llama.cpp/current`. In `.env`: `LLM_URL=http://127.0.0.1:8096`. Leer heißt: Fragen sind aus.

## Sprachbefehle

- "Zahnarzt am 3. Jänner um 14 Uhr"
- "morgen um 8 Müll rausbringen"
- "erinner mich in 20 Minuten an die Wäsche"
- "Erinnerung um 18:10, Kind baden"
- "jeden Dienstag um 20 Uhr Gym"
- "Küche erledigt"
- "Training Bankdrücken 3 mal 8 mit 60"
- "Verschieb Zahnarzt auf Dienstag um 9 Uhr", "Lösch den Termin Zahnarzt" (bei Serien nur das nächste Mal)

Fragen an die KI am Laptop:

- "Was steht morgen an?", "Wie hoch ist der Großglockner?", "Erklär mir ...", "Frag die KI ..."

Plugin "Handy":

- "Ruf Mama an" (öffnet das Telefon, auf Grün tippst du)
- "Schreib Mama: Ich komme später" (öffnet WhatsApp mit dem Text, senden tust du)
- "Lies WhatsApp vor" (neue Nachrichten, braucht einmal den Benachrichtigungszugriff)
- "Spiel Musik", "Pause", "Musik weiter", "Nächstes Lied" (immer über SAOS YT)
- "Öffne orf.at", "Such nach Wetter Linz"
- "Weck mich um 7 Uhr", "Timer 10 Minuten"

Was nicht eindeutig ist, öffnet das Formular mit dem erkannten Text.

## Plan als JSON

Einstellungen, "Plan einspielen (JSON)". Vorhandene Einträge bleiben, bei einem Fehler wird nichts übernommen. Beispiel: [`seed/seed.json`](seed/seed.json).

```json
[
  {"title": "Gym", "tag": "training", "weekdays": [2, 4], "time": "20:00", "durationMin": 120, "remindMin": 30},
  {"title": "Zahnarzt", "kind": "termin", "date": "2027-01-05", "time": "09:15", "remindMin": 60, "note": "Befund mitnehmen"}
]
```

| Feld | Bedeutung |
|---|---|
| `title` | Pflicht |
| `weekdays` oder `date` | genau eines: Serie (1 = Montag bis 7 = Sonntag) oder ein Tag (`JJJJ-MM-TT`) |
| `time` oder `slot` | höchstens eines: `HH:MM` oder `morgen`, `mittag`, `nachmittag`, `abend` |
| `remindMin` | Minuten vorher, 0 = genau zur Uhrzeit, ohne = keine Erinnerung |
| `durationMin`, `tag`, `note`, `kind` | optional, `kind` ist `task` oder `termin` |
| `pluginRef` | verbindet mit einem Plugin, zum Beispiel `{"pluginId": "training", "key": "gym"}` |

## Bixby-Taste

Drücken nimmt auf, nochmal drücken schickt ab. Nur bei entsperrtem Handy. Einmal einrichten, Handy per USB:

```
adb shell pm disable-user --user 0 com.samsung.android.bixby.agent
adb shell pm grant at.saos.miniclaw android.permission.READ_LOGS
```

Danach `scripts/install.sh` nochmal ausführen: Das Recht gilt erst, wenn die App neu startet.

Dann am Handy unter Einstellungen, Eingabehilfe, installierte Dienste "miniclaw: Bixby-Taste" einschalten.

Rückgängig: `adb shell pm enable com.samsung.android.bixby.agent` und `adb shell pm revoke at.saos.miniclaw android.permission.READ_LOGS`.

## Widget

In der App unter Einstellungen auf "Widget hinzufügen". Oder am Startbildschirm lange auf eine freie Stelle drücken, Widgets, miniclaw.

## Morgen-Check

1. [`STATUS.md`](STATUS.md) lesen. Handy anstecken, `scripts/install.sh`, dann das Widget hinzufügen und testen.
2. Whisper ist eingerichtet. Voice-Server starten und mit der eigenen Stimme testen.
3. Tailscale ist eingerichtet, die Dienste laufen nach dem Anmelden am Laptop. Prüfen: `systemctl --user status miniclaw-voice miniclaw-tailscale`.
4. Die Adresse steht schon in der App. Bei "nicht erreichbar" zuerst schauen, ob Tailscale am Handy an ist.
5. Samsung-Akku: Einstellungen, Gerätewartung, Akku, App-Energieverwaltung. "Nicht verwendete Apps in Standby" aus, miniclaw und Tailscale zu den Apps, die nie schlafen.
6. Neustart-Test aus [Issue #1](https://github.com/Saos-EBB/mr.slave/issues/1).
7. Medienlautstärke am Handy aufdrehen, "Morgen um 8 Müll rausbringen" einsprechen und prüfen, ob es richtig drinsteht.
