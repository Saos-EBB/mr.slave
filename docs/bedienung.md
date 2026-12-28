# Bedienung

## Sprachbefehle

- "Zahnarzt am 3. Jänner um 14 Uhr"
- "morgen um 8 Müll rausbringen"
- "erinner mich in 20 Minuten an die Wäsche"
- "Erinnerung um 18:10, Kind baden"
- "jeden Dienstag um 20 Uhr Gym"
- "Küche erledigt"
- "Training Bankdrücken 3 mal 8 mit 60"
- "Verschieb Zahnarzt auf Dienstag um 9 Uhr", "Lösch den Termin Zahnarzt" (bei Serien nur das nächste Mal)

Fragen an die KI am Laptop:

- "Was steht morgen an?", "Wie hoch ist der Großglockner?", "Erklär mir ...", "Frag die KI ..."

Module "Handy", "Musik" und "Nachrichten" (einzeln abschaltbar):

- "Ruf Mama an", "Mama anrufen" (öffnet das Telefon, auf Grün tippst du)
- "Schreib Mama: Ich komme später" (öffnet WhatsApp mit dem Text, senden tust du)
- "Ruf Schatz an", "Schreib meiner Frau: Bin gleich da" (Rufnamen unter Einstellungen, "Partner")
- "Nachrichten lesen", "Lies WhatsApp vor", "Was hat Mama geschrieben?", "Lies die letzte Nachricht vor" (braucht einmal den Benachrichtigungszugriff)
- "Spiel Rammstein Sonne" (erster Treffer), "Spiel Musik", "Pause", "Musik weiter", "Nächstes Lied" (immer über SAOS YT)
- "Öffne orf.at", "Such nach Wetter Linz"
- "Weck mich um 7 Uhr", "Timer 10 Minuten" (oder nur "10 Minuten")

## Andere Wörter

Du musst die Sätze oben nicht genau treffen:

- "Hey, kannst du mal Mama anrufen", "Klingel Mama an", "Sag Mama, ich komme um 8"
- "Merk dir Milch kaufen", "Vergiss nicht: Müll rausbringen", "Pack Milch auf die Liste" (ohne Tag gilt heute)
- "Ich hab die Küche gemacht", "Hak Küche ab", "Weg mit Zahnarzt", "Zahnarzt auf Montag verschieben"
- "Mucke an", "Ruhe", "Skip", "Ich will Rammstein hören"

Die ganze Liste steht in den Einstellungen unter "Befehle und Synonyme". Dort trägst du bei "Eigene" weitere Wörter ein, mit Beistrich getrennt. Drei Punkte stehen für den Teil, der jedes Mal anders ist: "funk ... an".

## Mehrere Aufgaben auf einmal

- "Morgen muss ich Küche putzen, Müll rausbringen und Mama anrufen" (drei Einträge für morgen)
- "Morgen um 8 Zahnarzt, um 10 einkaufen"
- "Timer 5 Minuten, dann spiel Rammstein"

Mit "dann", "danach" oder "außerdem" teilst du sicher. "Milch, Brot und Eier kaufen" bleibt eine Aufgabe. Eine Nachricht oder eine Frage gehört ans Ende, weil alles danach dazuzählt. Von mehreren Anrufen oder Apps bleibt nur das letzte Fenster vorne.

## Bericht

- "Mach mir einen Bericht", "Was ist los?", "Was muss ich machen?", "What to do?"

miniclaw liest vor und zeigt auf einer Seite:

- **Termine und Aufgaben:** heute noch offen und morgen
- **Zu tun aus Nachrichten:** worum dich jemand in den letzten 24 Stunden gebeten hat, Rechnungen, Fristen
- **Neue Chats:** zusammengefasst
- **Neue Mails:** Absender und Betreff
- **Aufträge an Claude:** was läuft und wo Änderungen warten

Unten stehen die Originale zum Nachprüfen, denn die KI kann etwas übersehen. Beim Schließen hört das Vorlesen auf. Was du schon erledigt hast, weiß miniclaw nur, wenn es in den Nachrichten steht.

Nur die Mails: "Welche Mails sind neu?"

## Chats und Mails zusammenfassen

- "Was hab ich verpasst?", "Was ist wichtig?", "Fass alles zusammen"
- "Fass meine Mails zusammen", "Fass WhatsApp zusammen", "Fass die Chats zusammen" (WhatsApp und Telegram)
- "Fass die Nachrichten von Mama zusammen"

Wichtiges kommt zuerst, von Werbung nur die Absender. Vorgelesen wird die Zusammenfassung, darunter stehen die Originale zum Nachprüfen, denn die KI kann etwas auslassen oder verdrehen.

miniclaw sieht nur, was als Benachrichtigung am Handy ankommt, und merkt es sich 24 Stunden. Zuerst zählt, was noch neu ist. Ist ein Chat beim Ankommen gerade offen, fehlt die Nachricht. Von Mails gibt es Betreff und Anfang.

Sprachnachrichten von WhatsApp liest miniclaw als Text vor, auch in der Zusammenfassung: "Nachrichten lesen", "Hör die Sprachnachrichten ab". Aufgeschrieben werden sie am Laptop. In der Datei steht kein Absender, zugeordnet wird nach Länge und Uhrzeit. Passen zwei, sagt miniclaw "Absender nicht sicher".

Nur die Sprachnachrichten zusammengefasst: "Mach mir einen Bericht über die Sprachnachrichten", "Was steht in den Voicemessages?"

## Aufträge an Claude

- "Claude, schau in saosgone, was offen ist", "Auftrag für Claude: ...", "Sag Claude, er soll ..."
- "Was macht Claude?", "Wie läuft der Auftrag?"

Nach dem Sprechen geht eine Seite auf. Prüf den Text, wähl das Projekt (meist ist es schon erkannt) und tipp auf "Starten". Vorher geht nichts an Claude. Im Tab "Claude" stehen alle Aufträge mit Ergebnis, dort hältst du sie auch an.

Ist ein Auftrag fertig, meldet sich das Handy. Dafür muss miniclaw im Hintergrund offen bleiben. Hast du es weggewischt, kommt die Meldung beim nächsten Öffnen. Liegt das Handy lange still, kann sie sich verspäten.

Claude ändert nie das Projekt selbst, sondern eine Kopie auf dem Zweig `miniclaw/<Nummer>`. Er geht vom letzten Commit aus und pusht nichts. Passt es dir, holst du es im Projekt mit `git merge miniclaw/<Nummer>`. Die Kopien liegen in `voice-server/jobs/`, weg kommen sie mit `git worktree remove <Ordner>`.

## Feste Befehle

- "Starte den Jobbot", "Such neue Jobs", "Jobbot Scrape"

Es geht eine Seite auf, die zeigt, was am Laptop startet. Erst "Starten" schickt es los. Am Ende kommt eine Meldung mit dem Ergebnis, etwa wie viele Jobs neu sind. Auf derselben Seite stehen der letzte Lauf und "Anhalten". Ohne Sprache: Einstellungen, "Befehle".

Der Befehl läuft im echten Projekt, ohne Claude, und wartet, wenn gerade ein Auftrag läuft. Welche es gibt, steht am Laptop: [Einrichtung](einrichtung.md#feste-befehle).

"Scrape" versteht Whisper schlecht, die ersten zwei Sätze gehen sicherer.

## Falsch verstanden

Hat miniclaw dich falsch gehört, tipp auf "Falsch verstanden" (unten in der Leiste oder oben im Formular) und schreib, was du gemeint hast. Das Falsche wird zurückgenommen, das Richtige ausgeführt. Was schon draußen ist, etwa ein gestarteter Timer, bleibt.

- **Immer:** "Haa" heißt ab jetzt überall "Hak".
- **Nur für diesen Satz:** richtig bei häufigen Wörtern wie "die" und bei Zahlen, dort ist es schon ausgewählt.

Alle Korrekturen stehen in den Einstellungen unter "Glossar öffnen", dort löschst du sie auch.

## Stimme und Unklares

Wann miniclaw spricht, stellst du unter "Stimme" in den Einstellungen ein oder sagst es:

- **An** ("Stimme an"): spricht immer.
- **Nur mit Kopfhörer** ("Stimme nur mit Kopfhörer"): ohne Kopfhörer steht alles nur am Bildschirm, auch vorgelesene Nachrichten. Ziehst du sie ab, ist sofort Ruhe. Bluetooth-Boxen und das Auto zählen als Kopfhörer, Android unterscheidet das nicht.
- **Aus** ("Stimme aus"): nur was du ausdrücklich vorlesen lässt, wird gesprochen.

Was nicht eindeutig ist, öffnet das Formular mit dem erkannten Text.

## Kalender

Der Monat als Raster. Blaue Punkte sind offene Einträge, grüne erledigte, mehr als vier werden nicht gezeigt. Tag antippen zeigt darunter seine Einträge, "+" trägt an diesem Tag ein. Die Pfeile oben blättern, ein Tipp auf "Kalender" springt zurück zu heute.

## Liste per WhatsApp

Einstellungen, "Partner": Namen der Person eintragen, wie er in den Kontakten steht (auch "<3"), und den Zugriff auf Benachrichtigungen einschalten. Dann schreibt sie dir:

- "./todo Milch kaufen" (heute)
- "./todo morgen um 17 Uhr Kind abholen"
- "./todo erinner mich um 18 Uhr an die Wäsche" (mit Erinnerung)

Geht nur, wenn WhatsApp am Handy eine Benachrichtigung zeigt. Ist der Chat gerade offen, kommt nichts an.

## Am Desktop

Meta+ß öffnet miniclaw als Fenster, Esc schließt es. Alles sieht aus wie am Handy, dazu gibt es unten ein Feld für Befehle. Dort tippst du, was du sonst sprichst:

- "schreib Mama ich komme um 8": Name, Nummer und Text prüfen, "Jetzt senden". Das Handy schickt es sofort ab.
- "ruf Mama an": nach "Jetzt anrufen" wählt das Handy.
- "Timer 10 Minuten", "spiel ...", "öffne ...": passiert am Handy.

Über dem Feld steht, ob das Handy verbunden ist. Ist es weg, kannst du trotzdem eintragen und abhaken, das geht später nach. Nachrichten und Anrufe gehen dann nicht, und auch nicht verspätet.

Ist das Handy gesperrt, wartet eine Nachricht, bis du es entsperrst. Bis dahin kannst du sie abbrechen.

## Plan als JSON

Einstellungen, "Plan einspielen (JSON)". Vorhandene Einträge bleiben, bei einem Fehler wird nichts übernommen. Beispiel: [`seed/seed.json`](../seed/seed.json).

```json
[
  {"title": "Gym", "tag": "training", "weekdays": [2, 4], "time": "20:00", "durationMin": 120, "remindMin": 30},
  {"title": "Zahnarzt", "kind": "termin", "date": "2027-01-05", "time": "09:15", "remindMin": 60, "note": "Befund mitnehmen"}
]
```

| Feld | Bedeutung |
|---|---|
| `title` | Pflicht |
| `weekdays` oder `date` | genau eines: Serie (1 = Montag bis 7 = Sonntag) oder ein Tag (`JJJJ-MM-TT`) |
| `time` oder `slot` | höchstens eines: `HH:MM` oder `morgen`, `mittag`, `nachmittag`, `abend` |
| `remindMin` | Minuten vorher, 0 = genau zur Uhrzeit, ohne = keine Erinnerung |
| `durationMin`, `tag`, `note`, `kind` | optional, `kind` ist `task` oder `termin` |
| `pluginRef` | verbindet mit einem Plugin, zum Beispiel `{"pluginId": "training", "key": "gym"}` |

## Widget

In der App unter Einstellungen auf "Widget hinzufügen". Oder am Startbildschirm lange auf eine freie Stelle drücken, Widgets, miniclaw.

## Chats am Desktop

Der Tab "Chats" zeigt nur die WhatsApp-Chats, die in `voice-server/chats.md` stehen. Vorlage: `voice-server/chats.example.md`. Änderungen gelten gleich nach dem Speichern, was miniclaw nicht versteht, steht rot im Tab.

- **Zeigen:** `sofort`, `sofort, wenn mein Name fällt` oder `nie`, dazu `zusammenfassen` (20 Uhr) oder `um 18:30 zusammenfassen`. Gemeldet wird auch, wenn das Fenster zu ist.
- **Sprachnachrichten:** `zusammenfassen, unter 20 Sekunden ganzer Text` oder `ganzer Text`.
- **Aufheben:** `90 Tage`. Danach löscht sie der Laptop.
- **Wichtig:** freier Text, geht als Hinweis an die KI am Laptop.

Antworten geht im Tab, gesendet wird nach dem OK. In Gruppen nur, solange ihre Benachrichtigung am Handy steht.

Es fehlt, was du selbst schreibst und was bei offenem Chat ankommt. War der Laptop länger als 24 Stunden aus, fehlt das Ältere.
