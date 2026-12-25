import 'package:flutter_test/flutter_test.dart';
import 'package:miniclaw/kernel/entry.dart';
import 'package:miniclaw/kernel/plan_import.dart';

void main() {
  test('liest alle Felder', () {
    final [entry] = parsePlan(
      '[{"title": "Arzt", "kind": "termin", "date": "2027-01-05", '
      '"time": "09:15", "remindMin": 30, "note": "Befund", "points": 5}]',
    );
    expect(entry.kind, EntryKind.termin);
    expect(entry.date?.iso, '2027-01-05');
    expect((entry.time, entry.remindMin, entry.note), ('09:15', 30, 'Befund'));
  });

  for (final (json, message) in const [
    ('kein json', 'kein gültiges JSON'),
    ('{}', 'keine Liste'),
    ('[]', 'keine Liste'),
    ('[7]', 'Eintrag 1: '),
    ('[{"title": "A", "weekdays": [8]}]', 'Eintrag 1 (A): Wochentage'),
    ('[{"title": "A", "date": "2027-02-30"}]', 'Eintrag 1 (A): Ein Feld'),
    ('[{"title": "A", "weekdays": ["Mo"]}]', 'Eintrag 1 (A): Ein Feld'),
  ]) {
    test('lehnt ab: $json', () {
      expect(
        () => parsePlan(json),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains(message),
          ),
        ),
      );
    });
  }
}
