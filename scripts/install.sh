#!/usr/bin/env bash
# Spielt die gebaute APK aufs angesteckte Handy und startet sie. Daten bleiben.
set -euo pipefail
adb="$HOME/Android/Sdk/platform-tools/adb"
apk="$(dirname "$0")/../app/build/app/outputs/flutter-apk/app-release.apk"
[ -f "$apk" ] || { echo "APK fehlt, zuerst bauen (siehe README)"; exit 1; }
"$adb" get-state >/dev/null 2>&1 || { echo "Kein Handy: Kabel anstecken und USB-Debugging erlauben"; exit 1; }
"$adb" install -r "$apk"
# Bis zum Abstecken erreicht die App den Voice-Server am Laptop übers Kabel.
"$adb" reverse tcp:8095 tcp:8095 >/dev/null
"$adb" shell am start -n at.saos.miniclaw/.MainActivity >/dev/null
echo "miniclaw ist installiert und offen."
