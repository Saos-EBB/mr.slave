# Entscheidungen

## 2026-12-25
- **Serien-Ausnahmen im Kernel:** Einzelne Serientage lassen sich auslassen oder verschieben (`entry_exception`). Ohne das müsste man für eine Ausnahme die ganze Serie ändern.
- **Keine Rezepte in Phase 1:** Essen ist ein späteres Plugin.
- **Punkte nur in `seed.json`:** Der Kernel hat kein Feld dafür, das Punkte-Plugin liest sie später.
- **Namen:** Repo `mr.slave`, App `miniclaw`, Android-ID `at.saos.miniclaw`. Die ID bleibt fix, sonst gilt die App als neu und die Daten kommen nicht mit.
- **`sqflite`:** SQLite am Gerät, nutzt die SQLite von Android.
- **`sqflite_common_ffi` (nur Tests):** dieselbe API am Laptop, damit Tests ohne Handy laufen.
- **`timezone`:** Dart kennt nur UTC und die Zone des Geräts, wir brauchen fest `Europe/Vienna`.
- **Rückgängig entfernt den Changelog-Eintrag:** So geht mehrmaliges Rückgängig Schritt für Schritt zurück. Ein Wiederherstellen gibt es dafür nicht.
- **Verschobene Serientage behalten ihren ursprünglichen Tag als Schlüssel:** Sonst kollidiert ein auf Donnerstag verschobenes Gym mit dem Gym am Donnerstag.
- **`material_ui`:** Material-Widgets, kommt mit der Flutter-Vorlage und bringt die deutschen Texte mit.
- **Export ohne Paket:** Der Speichern-Dialog von Android braucht nur etwas Kotlin in `MainActivity`. Die Datei wird in einer exklusiven Transaktion gelesen, weil `VACUUM INTO` auf Android 9 fehlt (SQLite zu alt).
- **Kein Android-Backup (`allowBackup=false`):** Sonst lädt Android die Datenbank von selbst zu Google. Daten bleiben am Gerät.
- **Rückgängig lässt den Seed in Ruhe:** Sonst würde es nach und nach die Startserien entfernen.
- **Gym ist eine Serie mit `pluginRef = training/gym`:** Welcher Plan gilt, ergibt sich aus dem ursprünglichen Wochentag, auch wenn der Tag verschoben wurde.
- **`app/assets/seed.json` ist ein Symlink auf `/seed`:** Flutter bündelt nur Dateien innerhalb der App.
- **`flutter_local_notifications`:** exakte Planung, Knöpfe und Neuplanung nach Neustart in einem Paket. Verlangt `compileSdk` 37 und Desugaring.
- **Erinnerungen einzeln für 14 Tage statt als Wiederholung:** Nur so stimmen ausgelassene, verschobene und erledigte Tage. Der Plan verlängert sich beim Öffnen der App und bei jedem Knopfdruck. Wer die App 14 Tage nicht anfasst, bekommt keine mehr.
- **Vor einem Verkauf:** Ab Android 13 braucht es die Erlaubnis für Benachrichtigungen, ab 14 die für exakte Alarme.
- **`completionFields` bekommt `Occurrence` statt `Entry`:** Gym ist eine Serie, erst der Tag entscheidet, welcher Plan gilt.
- **`PluginContext.changes` kommt dazu:** Der Training-Tab muss nach Abhaken und Rückgängig neu laden.
- **Plugin-API v1 kleiner als in der Spec:** Es fehlt alles, was Training nicht braucht (siehe Build-Log). `settings` braucht eine neue Kernel-Tabelle, also erst fragen.
- **Plugins sind neu eingebaut gleich an.** Ausschalten lässt ihre Daten liegen.
- **"Erledigt" in der Benachrichtigung erreicht Plugins nicht:** Der Hintergrund kennt nur den Kernel. Für Training egal (keine Werte), für ein Punkte-Plugin muss das vorher gelöst werden.
- **Trainingsplan steht im Code** (`plan.dart`), Bearbeiten in der App ist nicht verlangt.
