#!/usr/bin/env bash
# Prüft die Werkzeuge für miniclaw. Exit 1, wenn etwas fehlt, ohne das der App-Bau nicht geht.
export PATH="$HOME/flutter/bin:$HOME/Android/Sdk/platform-tools:$PATH"
env_file="$(dirname "$0")/../voice-server/.env"
[ -f "$env_file" ] && { set -a; . "$env_file"; set +a; }
fail=0
muss()  { if eval "$2" >/dev/null 2>&1; then echo "ok     $1"; else echo "FEHLT  $1"; fail=1; fi; }
voice() { if eval "$2" >/dev/null 2>&1; then echo "ok     $1"; else echo "offen  $1 (nur Voice)"; fi; }
muss  "flutter"            "command -v flutter"
muss  "adb"                "command -v adb"
muss  "Android SDK"        "ls $HOME/Android/Sdk/platforms/android-*"
if adb devices 2>/dev/null | grep -qw 'device$'; then echo "ok     Handy"; else echo "offen  Handy (für Step 4 und 7)"; fi
voice "whisper-cli"        '[ -x "$WHISPER_BIN" ]'
voice "Whisper-Modell"     '[ -f "$WHISPER_MODEL" ]'
voice "piper"              '[ -x "$PIPER_BIN" ]'
voice "Piper-Stimme"       '[ -f "$PIPER_VOICE" ]'
voice "tailscale"          "command -v tailscale"
exit $fail
