# Build-Log

## Step 43: Chats am Desktop
- Was: Tab "Chats" mit ausgewählten WhatsApp-Chats, Regeln in `chats.md`. Das Handy meldet neue Nachrichten von selbst, der Voice-Server speichert, fasst zusammen und meldet.
- Nicht gebaut: alte Chats aus der WhatsApp-Sicherung, eigene Nachrichten, der Tab am Handy.

## Step 42: Desktop-App
- Was: miniclaw als Fenster am Laptop, synchron mit dem Handy. WhatsApp und Anrufe gehen nach dem OK am Desktop sofort raus.
- Nicht gebaut: Erinnerungen am Desktop, Symbol in der Leiste.

## Step 41: Modul Befehle
- Was: "Starte den Jobbot" öffnet eine Seite mit OK, danach Meldung mit dem Ergebnis. Auch über die Einstellungen. Die Auftragsliste liegt jetzt im Kernel, weil zwei Module sie brauchen.
- Nicht gebaut: eigener Tab, Status "braucht Antwort" bei Claude.

## Step 40: Feste Befehle am Laptop
- Was: Der Voice-Server startet Befehle aus `commands.json` direkt im Projekt, ohne Claude. Aufs Handy kommt eine Kurzfassung der Ausgabe. Derselbe Befehl läuft nie zweimal zugleich, Anhalten beendet auch die Unterprogramme.
- Nicht gebaut: weitere Befehle, Zeitplan, Rückfragen.

## Step 39: Stimme nur mit Kopfhörer
- Was: Dritte Stufe neben An und Aus, in den Einstellungen und per Sprache. Kopfhörer weg stoppt das Vorlesen. Nicht Vorgelesenes bleibt stehen.
- Nicht gebaut: Zeiten ("nachts aus"), eigene Liste erlaubter Bluetooth-Geräte.

## Step 38: Sprachnachrichten werden erkannt
- Was: WhatsApp nennt sie "🎤 Hat eine Sprachnachricht gesendet (0:04)", das wird jetzt erkannt. Von gleich langen Dateien gilt die zeitlich nächste.
- Nicht gebaut: —

## Step 37: Bericht nur über Sprachnachrichten
- Was: "Mach mir einen Bericht über die Sprachnachrichten". Geht genauso mit Mails, Chats oder einer Person.
- Nicht gebaut: —

## Step 36: Bericht
- Was: Modul `report`. Auf Zuruf Termine, Aufgaben aus Nachrichten, neue Chats, neue Mails und Aufträge an Claude, vorgelesen und als Seite. Jedes Modul liefert seinen Teil selbst.
- Nicht gebaut: Bericht zu einer festen Uhrzeit, Aufgaben daraus mit einem Tipp eintragen.

## Step 35: Sprachnachrichten
- Was: Sprachnachrichten von WhatsApp werden am Laptop zu Text, beim Vorlesen und beim Zusammenfassen. Braucht das Recht "Speicher".
- Nicht gebaut: Telegram, Originalton abspielen, Texte über einen Neustart der App hinaus merken.

## Step 34: Modul Claude
- Was: Aufträge einsprechen, prüfen, Projekt wählen, starten, anhalten. Eigener Tab, Meldung am Handy, wenn einer fertig ist. Verhörer wie "Klaude" und "Cloud" sind ausgebessert.
- Nicht gebaut: Weiterreden mit Claude, Änderungen am Handy ansehen, Meldung bei weggewischter App.

## Step 33: Aufträge an Claude Code am Laptop
- Was: Der Voice-Server nimmt Aufträge für Projekte aus einem Ordner an und führt sie nacheinander aus. Jeder läuft in einer eigenen Arbeitskopie auf einem eigenen Zweig (`miniclaw/<Nummer>`), pushen ist gesperrt, nach einer Stunde ist Schluss.
- Nicht gebaut: mehrere gleichzeitig, Rückfragen von Claude, Zweige automatisch zusammenführen oder aufräumen.

## Step 32: Nachrichten lesen, auch wenn die Benachrichtigung weg ist
- Was: miniclaw merkt sich Chats, SMS und Mails 24 Stunden lang, nur am Handy. Neu verstanden: "Nachrichten lesen", "Was hat Mama geschrieben?", "Lies die letzte Nachricht vor", "Lies meine Mails vor". Ist nichts neu, kommen die letzten drei.
- Nicht gebaut: Dauer einstellbar, Nachrichten von vor der Installation.

## Step 31: Handy-Plugin in Module getrennt
- Was: Aus "Handy" wurden "Handy" (anrufen, öffnen, suchen, Wecker, Timer), "Musik" und "Nachrichten" (WhatsApp, Zusammenfassen). Jedes lässt sich einzeln abschalten. Die Verbindung zu Android und die Kontaktsuche liegen gemeinsam im Kernel.
- Nicht gebaut: "./todo" und Rufnamen als Modul (beide hängen am Kernel).

## Step 30: Glossar für Verhörer
- Was: "Falsch verstanden" nach dem Sprechen oder im Formular. Du schreibst, was du gemeint hast. miniclaw nimmt das Falsche zurück, führt das Richtige aus und bessert den Verhörer beim nächsten Mal selbst aus. Eigenes Modul, Liste zum Löschen in den Einstellungen.
- Nicht gebaut: Einträge von Hand anlegen, automatisch lernen ohne Tipp, Whisper mit der eigenen Stimme nachtrainieren.

## Step 29: Chats und Mails zusammenfassen
- Was: "Was hab ich verpasst?" oder "Fass meine Mails zusammen" fasst neue Nachrichten aus WhatsApp, Telegram, SMS und Gmail zusammen. Wichtiges zuerst, von Werbung nur die Absender. Nach App und Person filterbar. Darunter stehen die Originale. Das Modell läuft am eigenen Laptop.
- Nicht gebaut: Zugang zum Mail-Postfach (ganze Mails, alte Mails), Verlauf alter Chats, automatische Zusammenfassung, Antworten.

## Step 28: Mehrere Aufgaben in einem Satz
- Was: "Ruf Mama an und morgen um 8 Zahnarzt" macht beides, mit einer Meldung und einem Rückgängig. Der Tag gilt für die folgenden Teile weiter. Geteilt wird nur, wenn jeder Teil für sich verstanden wird, sonst bleibt der Satz ganz.
- Nicht gebaut: Rückfrage vor dem Ausführen, warten bis ein Anruf vorbei ist.

## Step 27: Synonyme
- Was: Jeder Befehl hat eine Liste anderer Sätze ("Klingel Mama an", "Merk dir ...", "Mucke an"). Einstellungen, "Befehle und Synonyme" zeigt sie alle und nimmt eigene dazu. Füllwörter am Anfang ("Hey", "Kannst du mal", "Ich muss") stören nicht. "Merk dir Milch kaufen" landet ohne Tag bei heute.
- Nicht gebaut: eingebaute Sätze ausblenden, Befehle durch das Modell erraten lassen.

## Step 26: Stimme schneller und abschaltbar
- Was: Piper bleibt am Laptop laufen. Ein kurzer Satz ist nach 0,5 s fertig statt nach 1,6 s, ein langer nach 2,1 s statt 3,7 s. "Stimme aus" und "Stimme an", auch in den Einstellungen. "Lies WhatsApp vor" und "Heute vorlesen" sprechen immer.
- Nicht gebaut: Stimme direkt am Handy, lange Texte satzweise abspielen.

## Step 25: Kalender als Monatsraster
- Was: Der Tab "Kalender" ersetzt "Woche". Punkte zeigen, was eingetragen (blau) und erledigt (grün) ist. Ein Tipp auf den Tag zeigt darunter seine Einträge, "+" trägt an diesem Tag ein.
- Nicht gebaut: Wischen zwischen Monaten, eigenes Wochenraster, Titel im Raster (bei Schriftgröße 15 passen nur etwa sechs Zeichen).

## Step 24: Anrufen verstehen
- Was: Whisper schreibt "ruft meine Frau an", das ging ins Formular. Jetzt gehen auch "ruft", "Ruf mal ... an", "Schatz anrufen", "Kannst du ... anrufen" und "Anruf bei ...". Mit Zeitangabe bleibt es ein Eintrag.
- Nicht gebaut: direkt wählen ohne Tipp auf Grün.

## Step 23: Rufnamen für den Partner
- Was: Der Kontakt darf "<3" heißen, gesprochen gelten "Schatz", "Schatzi", "Frau" und "die Hübsche", auch als "meine Frau" oder "der Hübschen". Vorgelesen wird der erste Rufname. Einstellungen, "Partner".
- Nicht gebaut: Rufnamen für andere Kontakte.

## Step 22: Liste per WhatsApp
- Was: Schreibt die Person aus den Einstellungen "./todo Milch kaufen", steht es sofort auf der Liste, auch wenn die App zu ist. Tag und Uhrzeit werden wie bei der Sprache verstanden, sonst gilt heute.
- Nicht gebaut: Antwort an die Person, mehrere Personen, Gruppen, Abhaken oder Löschen per WhatsApp.

## Step 21: Timer verstehen
- Was: Whisper macht aus "Timer" oft "Teile", "Keime" oder "Keine". Steht nur so ein Wort mit einer Dauer im Satz, startet der Timer. Neu: "5 min", "halbe Stunde", "1 Stunde 30 Minuten", nur "5 Minuten".
- Nicht gebaut: Wort-Hinweis an Whisper (`--prompt`). Er half nicht und erfand bei Stille Wörter.

## Step 20: "Spiel <Titel>"
- Was: "Spiel Rammstein Sonne" sucht in SAOS YT und spielt den ersten Treffer. Braucht SAOS YT mit `MEDIA_PLAY_FROM_SEARCH` (Branch `feat/play-from-search`).
- Nicht gebaut: Auswahl zwischen mehreren Treffern, Interpret und Titel getrennt.

## Step 19: README als Übersicht
- Was: README passt auf zwei Bildschirmseiten und verlinkt auf die Details. Anleitungen stehen unverändert in `einrichtung.md` und `bedienung.md`.
- Nicht gebaut: eigene `overview.md` (wäre doppelt), Screenshots.

## Step 18: Fragen an die KI am Laptop
- Was: Fragen ("Was ...", "Wie ...", "Muss ich ...", "Frag die KI ...") beantwortet ein lokales Modell. Die Antwort steht in der App und wird vorgelesen. Datum und Termine der nächsten 8 Tage gehen mit.
- Nicht gebaut: Rückfragen mit Gedächtnis, Internet, Einstufung durch das Modell (feste Regeln reichen bisher), Termine über die KI ändern.

## Step 17: Bixby-Taste über das Systemprotokoll
- Was: Der Tastenfilter aus Step 15 ist raus, miniclaw erkennt den Druck an der Meldung im Systemprotokoll. Bixby ist am Handy deaktiviert.
- Nicht gebaut: Sprechen bei gesperrtem Handy, lang oder doppelt drücken.

## Step 16: Befehle so annehmen, wie Whisper sie schreibt
- Was: "Teime", "Weckt mich", "Spielmusik", "Musikpause" und Anführungszeichen werden verstanden. Neu: "Öffne WhatsApp", "Mach den Browser auf".
- Nicht gebaut: Raten bei falsch gehörten Webadressen ("orf.at" kam als "auf Art" an).

## Step 15: Bixby-Taste
- Was: Die Bixby-Taste öffnet miniclaw und nimmt auf, der zweite Druck schickt ab. Einschalten in den Eingabehilfen, "miniclaw: Bixby-Taste".
- Nicht gebaut: Sprechen bei gesperrtem Handy, lang drücken, doppelt drücken.

## Step 14: Handy per Sprache
- Was: Plugin "Handy" (anrufen, WhatsApp schreiben und vorlesen, Browser, Musik über SAOS YT, Wecker, Timer). Termine in miniclaw per Sprache verschieben und löschen. Artikel vor dem Namen stören nicht mehr ("Die Küche ist erledigt").
- Nicht gebaut: Samsung-Kalender, WhatsApp automatisch senden, Anruf ohne Tippen, Sprachnachrichten, Einstufung durch ein Modell.

## Step 13: Plan als JSON
- Was: "Plan einspielen (JSON)" und "Alle Einträge löschen" in den Einstellungen. Die App startet jetzt leer, `seed.json` wird nicht mehr von selbst eingespielt.
- Nicht gebaut: Plan als JSON ausgeben, doppelte Einträge erkennen.

## Step 12: Sprache ohne Kabel
- Was: Voice-Server und Tailscale laufen als Dienste des Benutzers. Das Handy erreicht den Server über HTTPS im eigenen Tailnet.
- Nicht gebaut: Betrieb ohne Anmeldung am Laptop (Linger), Zugriffsregeln im Tailnet.

## Step 11: "Erinnerung um 18:10, Kind baden"
- Was: Sätze, die mit "Erinnerung" anfangen, setzen jetzt wirklich eine Erinnerung. Vorher wurde ein Eintrag ohne Erinnerung gespeichert.
- Nicht gebaut: automatische Erinnerung für jeden Eintrag mit Uhrzeit.

## Step 10: Release-Build
- Was: Am Handy läuft jetzt der Release-Build. `keep.xml` hält das Symbol der Benachrichtigung, das der Build sonst entfernt.
- Nicht gebaut: eigener Signaturschlüssel (weiter der Debug-Schlüssel, deshalb bleiben die Daten beim Update erhalten).

## Step 9: Whisper
- Was: whisper.cpp v1.9.6 mit Vulkan, Modell large-v3-turbo-q5_0, Parser versteht "am 3, Jänner", `install.sh` verbindet das Handy mit dem Voice-Server.
- Nicht gebaut: Wortliste für Whisper (siehe Decisions), dauerhaft geladener `whisper-server`, Autostart des Voice-Servers.

## Step 8: Widget für den Startbildschirm
- Was: Widget mit den offenen Einträgen von heute, Abhaken direkt im Widget, "Widget hinzufügen" in den Einstellungen, `scripts/install.sh`.
- Nicht gebaut: Scrollen (bis 8 Einträge, dann "+ n weitere"), Wochen-Widget, Mikro im Widget.

## Step 7: APK und README
- Was: Debug-APK gebaut, installiert, gestartet, README mit Morgen-Check.
- Nicht gebaut: Release-Signierung.

## Step 6: Voice
- Was: Voice-Server mit `/stt`, `/tts`, `/health` und Test-Modus, `LaptopVoice`, regelbasierter Parser, Mikro-Knopf, Vorlesen der Bestätigung, "Heute vorlesen", Sprachbefehl fürs Training.
- Nicht gebaut: "halb neun" und Ähnliches (geht ins Formular), Dauer-Zuhören, Neuversuche im Hintergrund.

## Step 5: Plugin-API und Training
- Was: `PluginHost` (Registry, Events, an/aus), `PluginContext` mit `entries`, `db`, `changes`, Training-Plugin mit Tab, Feldern beim Abhaken und Verlauf.
- Nicht gebaut: `notify()`, `speak()`, `settings`, `version` und `dayStarted` (kein Plugin braucht sie), Sprachmuster (Step 6), Plan in der App bearbeiten.

## Step 4: Erinnerungen
- Was: exakte Benachrichtigungen für 14 Tage im Voraus, Knöpfe "Erledigt" und "10 min später" (auch bei beendeter App), Abgleich nach jeder Änderung. Uhrzeit zum Eintippen, Schrift nie unter Faktor 1,0.
- Nicht gebaut: Berechtigungen für Android 13+, eigene Töne, Erinnerung ohne Uhrzeit.

## Step 3: Kernel-UI
- Was: Heute, Woche, Bearbeiten, Einstellungen mit Export, Rückgängig-Leiste, Seed aus `KEVIN.md`.
- Nicht gebaut: Plugins an/aus (Step 5), Voice-URL und Token (Step 6), Export-Paket.

## Step 2: Kernel-Daten
- Was: Schema v1, `Entry`, `Day` (Wien, sicher bei Zeitumstellung), `EntryActions` mit Changelog und Rückgängig, einzelne Serientage auslassen und verschieben.
- Nicht gebaut: Event-Bus (Step 5), Seed und Export (Step 3), `uuid`-Paket.

## Step 1: Gerüst
- Was: Flutter-App (nur Android), Voice-Server mit Token-Prüfung auf `127.0.0.1`, strenge Lints, erste Tests.
- Nicht gebaut: `/stt` und `/tts` (Step 6), Theme und Ansichten (Step 3), Pakete auf Vorrat.

## Step 0: Setup-Check
- Was: `scripts/setup-check.sh`, `STATUS.md`.
- Nicht gebaut: automatische Installation fehlender Werkzeuge.

## Specs ins Repo
- Was: `SPEC.md`, `KEVIN.md` mit drei Ergänzungen (siehe `decisions.md`), `.gitignore`.
- Nicht gebaut: noch kein Code.
