# Status

Nächster Step: 1 (Gerüst)

## Step 0: Setup-Check
Getestet mit `scripts/setup-check.sh`:

```
ok     flutter
ok     adb
ok     Android SDK
ok     Handy
offen  whisper-cli (nur Voice)
offen  Whisper-Modell (nur Voice)
offen  piper (nur Voice)
offen  Piper-Stimme (nur Voice)
offen  tailscale (nur Voice)
```

Flutter 3.50.4 (Dart 3.14.4) liegt in `~/flutter`, nicht im PATH. Android-Lizenzen bestätigt.

Offen für Kevin (erst vor Step 6): whisper-cli + Modell, Piper + Stimme, Tailscale. Bis dahin läuft der Voice-Server im Test-Modus.
