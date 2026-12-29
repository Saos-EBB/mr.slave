#!/usr/bin/env bash
# Baut die Desktop-App im Container. Ergebnis: app/build/linux/x64/release/bundle
set -euo pipefail
repo="$(cd "$(dirname "$0")/.." && pwd)"
flutter="$HOME/flutter"
podman build -q -t miniclaw-desktop-build "$repo/desktop" >/dev/null
# Gleiche Pfade wie am Laptop, sonst passen die Verweise von Flutter nicht.
podman run --rm --userns=keep-id --security-opt label=disable \
  -v "$flutter:$flutter" -v "$HOME/.pub-cache:$HOME/.pub-cache" -v "$repo:$repo" \
  -e HOME=/tmp -e PUB_CACHE="$HOME/.pub-cache" -e PATH="$flutter/bin:/usr/bin:/bin" -w "$repo/app" \
  miniclaw-desktop-build flutter build linux --release -t lib/main_desktop.dart
