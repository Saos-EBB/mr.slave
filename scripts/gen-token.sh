#!/usr/bin/env bash
# Gibt ein neues Token für VOICE_TOKEN aus.
set -euo pipefail
od -An -N16 -tx1 /dev/urandom | tr -d ' \n'
echo
