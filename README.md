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

Er lauscht nur auf `127.0.0.1:8095`. Nach außen, nur ins eigene Tailnet:

```bash
tailscale serve --bg 8095
```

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

## Sprachbefehle

- "Zahnarzt am 3. Jänner um 14 Uhr"
- "morgen um 8 Müll rausbringen"
- "erinner mich in 20 Minuten an die Wäsche"
- "Erinnerung um 18:10, Kind baden"
- "jeden Dienstag um 20 Uhr Gym"
- "Küche erledigt"
- "Training Bankdrücken 3 mal 8 mit 60"

Was nicht eindeutig ist, öffnet das Formular mit dem erkannten Text.

## Widget

In der App unter Einstellungen auf "Widget hinzufügen". Oder am Startbildschirm lange auf eine freie Stelle drücken, Widgets, miniclaw.

## Morgen-Check

1. [`STATUS.md`](STATUS.md) lesen. Handy anstecken, `scripts/install.sh`, dann das Widget hinzufügen und testen.
2. Whisper ist eingerichtet. Voice-Server starten und mit der eigenen Stimme testen.
3. Tailscale auf Laptop und Handy einrichten, Voice-Server starten, `tailscale serve --bg 8095`.
4. In der App unter Einstellungen die Adresse (`https://<laptop>.<tailnet>.ts.net`) eintragen. Dort steht noch `http://127.0.0.1:8095` vom Test, das Token stimmt schon.
5. Samsung-Akku: Einstellungen, Gerätewartung, Akku, App-Energieverwaltung. "Nicht verwendete Apps in Standby" aus, miniclaw und Tailscale zu den Apps, die nie schlafen.
6. Neustart-Test aus [Issue #1](https://github.com/Saos-EBB/mr.slave/issues/1).
7. Medienlautstärke am Handy aufdrehen, "Morgen um 8 Müll rausbringen" einsprechen und prüfen, ob es richtig drinsteht.
