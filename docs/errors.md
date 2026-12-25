# Fehler

## Uhrzeitauswahl stürzt ab (`BoxConstraints ... NOT NORMALIZED`)
- **Ursache:** Systemschrift am Note 8 auf 0,8. Flutter rechnet die Höhe des Fensters mal Schriftfaktor (252 x 0,8 = 201,6), verlangt aber mindestens 216.
- **Fix:** Die App begrenzt den Schriftfaktor nach unten auf 1,0 (`app.dart`). Damit gilt auch die Mindestschrift 15 wirklich.
- **Test:** "Uhrzeit eintippen, auch bei kleiner Systemschrift".
