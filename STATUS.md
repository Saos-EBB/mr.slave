# Status

Nächster Step: 2 (Kernel-Daten)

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

Commit: `1f2f2f5`

## Step 1: Gerüst
Getestet:
- App: `flutter analyze` ohne Funde, `flutter test` 1/1, `flutter build apk --debug` ok (mit Java 25).
- Voice-Server: `dart analyze` ohne Funde, `dart test` 3/3. Echt gestartet: ohne Token 401, mit Token 404, lauscht nur auf `127.0.0.1`.
