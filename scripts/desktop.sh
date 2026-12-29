#!/usr/bin/env bash
# Startet die Desktop-App. Adresse und Token kommen aus voice-server/.env.
set -euo pipefail
repo="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
app="$repo/app/build/linux/x64/release/bundle/miniclaw"
[ -x "$app" ] || { echo "Desktop-App fehlt, zuerst scripts/build-desktop.sh"; exit 1; }
wert() { sed -n "s/^$1=//p" "$repo/voice-server/.env" | tail -1; }
port="$(wert VOICE_PORT)"
MINICLAW_TOKEN="$(wert VOICE_TOKEN)"
export MINICLAW_TOKEN MINICLAW_URL="http://127.0.0.1:${port:-8095}"
exec "$app"
