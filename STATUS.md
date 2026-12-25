# Status

Nächster Step: 4 (Erinnerungen)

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

Commit: `b15b939`

## Step 2: Kernel-Daten
Getestet: `flutter analyze` ohne Funde, `flutter test` 18/18 (Rückgängig, Serien, Auslassen und Verschieben, Soft Delete, Zeitumstellung 28.03. und 31.10.2027). SQLite bisher nur am Laptop, noch nicht am Handy.

Commit: `026c6f9`

## Step 3: Kernel-UI
Getestet:
- `flutter analyze` ohne Funde, `flutter test` 25/25.
- Am Note 8: Start ohne Absturz, Heute und Woche aus dem Seed, Abhaken und Rückgängig, Bearbeiten öffnen, Export. Die exportierte Datei besteht `integrity_check` und enthält alle 14 Serien.
- Nicht am Handy getestet, nur per Widget-Test: Anlegen, Löschen, Auslassen. Verschieben nur in den Kernel-Tests.
