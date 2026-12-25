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
