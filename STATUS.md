# Status

Phase 1, Widget, Sprache, Handy-Befehle und Fragen an die KI sind gebaut und in `main`. Offen für Kevin: Morgen-Check in `docs/einrichtung.md`.

**Offen für Kevin:**
- Neustart-Test, Issue #1
- Sprache mit eigener Stimme testen
- Testreste in der App löschen: "Testerinnerung" (25.12.) und "Müll rausbringen" (26.12., 8:00). In Downloads liegt `miniclaw-2026-12-25.db` vom Export-Test.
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

Commit: `bb64484`

## Step 4: Erinnerungen
Getestet:
- `flutter analyze` ohne Funde, `flutter test` 32/32.
- Am Note 8 mit `dumpsys alarm`: 26 Alarme aus dem Seed, alle exakt (`window=0`).
- App beendet, Erinnerung für 03:01 kam um 03:01:01. "10 min später" setzte den Alarm auf 03:11:22, er überlebte ein App-Update.
- Uhrzeit im Eintrag geändert: Alarm sofort auf 03:06 umgestellt. "Erledigt" bei offener App: abgehakt, Liste sofort aktuell, Alarm weg.

**Nicht getestet:** Neustart (`adb reboot`), "Erledigt" bei beendeter App.

Commit: `c0ea2f0`

## Step 5: Plugin-API und Training
Getestet:
- `flutter analyze` ohne Funde, `flutter test` 39/39. Darin: Plugin aus, Gym lässt sich normal abhaken. Plugin kommt nicht an fremde Tabellen. Rückgängig stellt Trainingswerte wieder her.
- Am Note 8 angesehen: Training-Tab, Einstellungen, Formular beim Abhaken. Werte dort nicht gespeichert.

Commit: `0df2942`

## Step 6: Voice
Getestet:
- Voice-Server: `dart analyze` ohne Funde, `dart test` 6/6. Echt mit Piper (`thorsten-high`) gelaufen.
- App: `flutter analyze` ohne Funde, `flutter test` 85/85, darin alle Beispielsätze aus der Spec.
- Am Note 8 über USB (`adb reverse`), Medien stumm: aufnehmen, eintragen, bestätigen, Vorlesen läuft im Player. Server aus: Mikro grau, "Voice-Server nicht erreichbar".

**Nicht getestet:** echte Spracherkennung (Whisper fehlt, Test-Modus antwortet fest mit "morgen um 8 Müll rausbringen"), Verbindung über Tailscale, Klang der Stimme am Handy.

Commit: `b882e22`

## Step 7: APK
Getestet: App `flutter test` 85/85, Voice-Server `dart test` 6/6, beide Analysen ohne Funde, `flutter build apk --debug` ok. Am Note 8 installiert und gestartet: 0 Abstürze, 0 Flutter-Fehler im Log, 26 Alarme geplant.

Commit: `f79316c`

## Step 8: Widget
Getestet: `flutter analyze` ohne Funde, `flutter test` 86/86, Debug-APK gebaut, Widget steht im Manifest der APK.

**Nicht getestet:** das Widget selbst. Das Handy war nicht mehr am Kabel, Aussehen und Abhaken im Widget hat noch niemand gesehen. Am Handy ist noch die Version ohne Widget.

Commit: `675278b`

## Step 9: Whisper
Getestet: sechs Aufnahmen über den laufenden Server (`/stt`), je etwa 3 s, die fünf Sätze richtig, Stille ergibt "Amen." und landet im Formular. `flutter test` 87/87, voice-server 6/6, beide ohne Analyse-Funde.

**Nicht getestet:** echte Stimme übers Handy-Mikro. Die Aufnahmen kamen von Piper. "Gym" und ein kurzes "Küche erledigt" wurden dabei falsch verstanden.

Commit: `b1412c7`

## Step 10: Release-Build
Am Note 8 geprüft: Widget zeigt die offenen Einträge, Abhaken bei beendeter App (3 s), Tipp öffnet die App, 26 Erinnerungen geplant, Voice-Server erreichbar.

**Nicht getestet:** ob eine Erinnerung mit dem Release-Build wirklich erscheint. Geplant ist sie.

Commit: `e9fe4ce`

## Step 11: Erinnerungen
`flutter test` 92/92, keine Analyse-Funde. Am Note 8 mit dem Release-Build geprüft: Testerinnerung kam um 20:52 bei beendeter App, "Erledigt" in der Benachrichtigung hakt den Eintrag ab.

**Nicht getestet:** "Erinnerung um …" mit echter Stimme, Neustart des Handys (Issue #1).

Commit: `574bf6f`

## Step 12: Sprache ohne Kabel
Am Note 8 geprüft: App meldet "Verbunden" über Tailscale, ohne `adb reverse`. Whisper antwortet über den Dienst.

**Nicht getestet:** ob beide Dienste nach einem Laptop-Neustart von selbst kommen.

Commit: `4b66afa`

## Step 13: Plan als JSON
`flutter test` 101/101, keine Analyse-Funde. Am Note 8 geprüft: Export, dann alle Einträge gelöscht. Liste bleibt nach Neustart der App leer, keine Erinnerung mehr geplant.

**Nicht getestet:** "Plan einspielen" mit einer echten Datei am Handy.

Commit: `1f0acc7`

## Step 14: Handy per Sprache
`flutter test` 138/138, keine Analyse-Funde. Am Note 8 gesehen: App startet, Plugin "Handy" ist da, SAOS YT und WhatsApp sind erreichbar.

**Nicht getestet:** die Befehle selbst mit echter Stimme am Handy.

Commit: `92179b0`

## Step 15: Bixby-Taste
`flutter test` 139/139, keine Analyse-Funde. Am Note 8 installiert, der Dienst steht in den Eingabehilfen.

**Nicht getestet:** die Taste selbst, und ob sich Bixby trotzdem mit öffnet.

Commit: `b7e9a33`

## Step 16: Befehle so annehmen, wie Whisper sie schreibt
`flutter test` 146/146, keine Analyse-Funde, Release-Build ok. Whisper mit Computerstimme geprüft.

**Offen:** Kevin meldet, am Handy gehen nur Termine und SAOS YT, und die Bixby-Taste öffnet Bixby. Noch nicht am Handy untersucht.

Commit: `6f4046e`

## Step 17: Bixby-Taste über das Systemprotokoll
`flutter test` 146/146, keine Analyse-Funde. Am Note 8 mit nachgestelltem Tastendruck geprüft: erster Druck nimmt auf, zweiter schickt ab.

**Nicht getestet:** die echte Taste mit dieser Version, und ob sie nach einem Neustart des Handys noch geht.

Commit: `72946e7`

## Step 18: Fragen an die KI am Laptop
App 150/150 Tests, Server 8/8, keine Analyse-Funde. 16 echte Fragen an Gemma 4 E4B: 2 bis 6 s pro Antwort.

**Nicht getestet:** Fragen mit echter Stimme vom Handy. Mit geladenem Modell ist der Auslagerungsspeicher am Laptop voll, frei bleiben etwa 7 GB RAM.

Commit: `63f6c6d`

## Step 20: "Spiel <Titel>"
App 152/152 Tests. Am Note 8: SAOS YT nimmt den Suchbegriff an und spielt den ersten Treffer, frisch gestartet und schon offen.

**Nicht getestet:** mit echter Stimme.

Commit: `f8e6dad`

## Step 21: Timer verstehen
App 167/167 Tests, mit echten Whisper-Texten.

**Nicht getestet:** mit echter Stimme, und ob die Samsung-Uhr den Timer startet (per adb nicht erlaubt).

Commit: `0104797`

## Step 22: Liste per WhatsApp
App 179/179 Tests, keine Analyse-Funde, am Note 8 installiert.

**Nicht getestet:** eine echte WhatsApp-Nachricht. Der Zugriff auf Benachrichtigungen ist noch aus.

Commit: `1711bdc`

## Step 23: Rufnamen für den Partner
App 188/188 Tests, keine Analyse-Funde, am Note 8 installiert.

**Nicht getestet:** mit echter Stimme, und eine echte "./todo"-Nachricht.

Commit: `ae47f96`

## Step 24: Anrufen verstehen
Handy-Plugin 73/73 Tests. Ursache mit echtem Whisper nachgestellt.

**Nicht getestet:** mit Kevins Stimme.

Commit: `bfea27a`

## Step 25: Kalender als Monatsraster
App 197/197 Tests, keine Analyse-Funde. Am Note 8 angesehen: Dezember mit drei Punkten bei heute, Einträge darunter. Dabei gesehen: Ein echtes "./todo" (Step 22) ist angekommen.

**Nicht getestet:** Blättern und Antippen am Handy, nur im Test.

Commit: `90b0051`

## Step 26: Stimme schneller und abschaltbar
App 198/198 Tests, Voice-Server 9/9, keine Analyse-Funde. Zeiten am laufenden Voice-Server gemessen, ohne den Weg zum Handy. Piper belegt dauerhaft etwa 370 MB RAM.

**Nicht getestet:** die gefühlte Verzögerung am Handy.

Commit: `1811a70`

## Step 27: Synonyme
App 241/241 Tests, keine Analyse-Funde.

**Nicht getestet:** mit echter Stimme.

Commit: `656d31d`

## Step 28: Mehrere Aufgaben in einem Satz
App 262/262 Tests, keine Analyse-Funde.

**Nicht getestet:** mit echter Stimme, und zwei Apps hintereinander am Handy.

Commit: `770beee`

## Step 29: Chats und Mails zusammenfassen
App 271/271 Tests, Voice-Server 11/11, keine Analyse-Funde. Mit erfundenen Nachrichten am echten Modell geprüft: 1 bis 13 s, nach einer Pause länger. Am Note 8 installiert, zusammen mit Step 26 bis 28.

**Nicht getestet:** mit echten Benachrichtigungen am Handy, besonders Gmail und Telegram.

Commit: `0acd424`

## Step 30: Glossar für Verhörer
App 276/276 Tests, keine Analyse-Funde.

**Nicht getestet:** mit echter Stimme.

Commit: `48cc475`

## Step 31: Handy-Plugin in Module getrennt
App 277/277 Tests, keine Analyse-Funde. Alle bisherigen Befehle laufen unverändert durch dieselben Tests.

**Nicht getestet:** mit echter Stimme.

Commit: `4b103bc`

## Step 32: Nachrichten lesen
App 291/291 Tests, keine Analyse-Funde. Ursache am Handy geprüft: Der Zugriff steht, die Benachrichtigungen waren beim Fragen schon weg.

**Nicht getestet:** mit echten Nachrichten.

Commit: `d67633a`

## Step 33: Aufträge an Claude Code am Laptop
Voice-Server 18/18 Tests, keine Analyse-Funde. Mit echtem Claude Code in einem Wegwerf-Projekt geprüft: Änderung in 15 s auf eigenem Zweig, Pushen verweigert, Projekt unberührt.

**Nicht getestet:** lange Aufträge.

Commit: `4494004`

## Step 34: Modul Claude
App 302/302 Tests, keine Analyse-Funde. Am Note 8 mit echtem Claude Code geprüft: Frage an `mr.slave` gestartet, App im Hintergrund, Meldung nach rund 15 s, keine Kopie übrig.

**Nicht getestet:** mit echter Stimme, Meldung bei langem Auftrag und ausgeschaltetem Bildschirm.

Commit: `02d5ece`

## Step 35: Sprachnachrichten
App 305/305, Voice-Server 19/19 Tests, keine Analyse-Funde. Eine Opus-Datei mit Computerstimme kam über den laufenden Server richtig als Text zurück, in 14 s, während Brave die Grafikeinheit zu rund 77 % belegte.

**Nicht getestet:** echte Sprachnachricht samt Text der Benachrichtigung.

Commit: `224c8f0`

## Step 36: Bericht
App 315/315, Voice-Server 20/20 Tests, keine Analyse-Funde. Aufgabensuche mit echtem Gemma an vier erfundenen Beispielen geprüft: alle richtig, 1 bis 9 s.

**Nicht getestet:** mit echten Nachrichten und echter Stimme.

Commit: `f82db2f`

## Step 37: Bericht nur über Sprachnachrichten
App 321/321 Tests, keine Analyse-Funde.

**Nicht getestet:** mit echten Sprachnachrichten.

Commit: `4579ee6`

## Step 38: Sprachnachrichten werden erkannt
App 322/322 Tests, keine Analyse-Funde. Text der Benachrichtigung, Längen und Uhrzeiten an drei echten Sprachnachrichten abgeglichen.

**Nicht getestet:** ganzer Ablauf mit echter Stimme.

Commit: `0970b99`

## Step 39: Stimme nur mit Kopfhörer
App 322/322 Tests, keine Analyse-Funde.

**Nicht getestet:** mit echten Kopfhörern.

Commit: `e86131a`

## Step 40: Feste Befehle am Laptop
Voice-Server 24/24 Tests, keine Analyse-Funde.

**Nicht getestet:** ein echter Scrape vom Handy aus.

Commit: `303ee44`

## Step 41: Modul Befehle
App 335/335, Voice-Server 24/24 Tests, keine Analyse-Funde. Über den laufenden Server startet `npm run scrape` im echten Projekt, geprüft mit einem abgeschalteten und einem unbekannten Portal.

**Nicht getestet:** am Handy, echter Scrape.

Commit: `b1c1dc4`

## Step 42: Desktop-App
Getestet:
- App: `dart analyze` ohne Funde, `flutter test` 353/353. Voice-Server: `dart analyze` ohne Funde, `dart test` 31/31.
- Desktop-App echt gestartet, gegen Test-Server und nachgespieltes Handy: Abgleich, Abhaken, WhatsApp bestätigen, warten, abbrechen, Esc.
- Note 8: APK installiert, Recht zum Anrufen und neue Eingabehilfe an. Mit der echten Desktop-App: Einträge gleich, anlegen und löschen kommt an, löschen auch bei ausgeschaltetem Bildschirm im erzwungenen Tiefschlaf (unter 1 s), Kontaktsuche bis zur Bestätigungsseite.
- Meta+ß startet die App, ein zweiter Druck springt zum offenen Fenster.

Noch nicht getestet: echte WhatsApp, echter Anruf, Mikrofon am Desktop, Stunden im Akkubetrieb.

Offen für Kevin: WhatsApp und Anruf selbst testen, danach abnehmen. Erst dann die alte Kachel `todo.py` löschen.

## Step 43: Chats am Desktop
App 360/360, Voice-Server 43/43 Tests, keine Analyse-Funde. Zusammenfassungen mit erfundenen Nachrichten am echten Modell geprüft.

**Nicht getestet:** mit echten Chats, echte Gruppen-Antwort, stummgeschaltete Gruppen.

Offen für Kevin: Namen in `voice-server/chats.md` eintragen.
