import 'package:flutter_test/flutter_test.dart';
import 'package:miniclaw/kernel/day.dart';
import 'package:miniclaw/kernel/entry.dart';
import 'package:miniclaw/kernel/voice/parser.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  // Freitag, 25.12.2026, 10:15:30.
  final now = tz.TZDateTime(vienna, 2026, 12, 25, 10, 15, 30);

  String? describe(String text) => switch (parseCommand(text, now)) {
    CreateCommand(entry: final e) => [
      e.title,
      e.date?.iso ?? (e.weekdays.toList()..sort()).join(','),
      e.time ?? e.slot?.name ?? '-',
      if (e.remindMin case final min?) 'erinnern $min',
    ].join(' | '),
    MoveCommand(:final query, :final to) =>
      'verschieben | $query | '
          '${to.date?.iso ?? '-'} | ${to.time ?? to.slot?.name ?? '-'}',
    DeleteCommand(:final query) => 'löschen | $query',
    CompleteCommand(:final query) => 'erledigt | $query',
    null => null,
  };

  const understood = {
    // Aus der Spec.
    'Zahnarzt am 3. Jänner um 14 Uhr': 'Zahnarzt | 2027-01-03 | 14:00',
    'morgen um 8 Müll rausbringen': 'Müll rausbringen | 2026-12-26 | 08:00',
    'erinner mich in 20 Minuten an die Wäsche':
        'Wäsche | 2026-12-25 | 10:36 | erinnern 0',
    'jeden Dienstag um 20 Uhr Gym': 'Gym | 2 | 20:00',
    'Küche erledigt': 'erledigt | Küche',
    // So wie Whisper schreibt.
    'Zahnarzt am 3. Januar um 14.30 Uhr.': 'Zahnarzt | 2027-01-03 | 14:30',
    'Morgen um acht Uhr Müll rausbringen.':
        'Müll rausbringen | 2026-12-26 | 08:00',
    'Erinnere mich in zwanzig Minuten an die Wäsche.':
        'Wäsche | 2026-12-25 | 10:36 | erinnern 0',
    'Zahnarzt am 3, Jänner um 14 Uhr.': 'Zahnarzt | 2027-01-03 | 14:00',
    'Erinnerung um 18.10 Uhr. Kind baden.':
        'Kind baden | 2026-12-25 | 18:10 | erinnern 0',
    'Erinnerung: Kind baden um 18:10 Uhr':
        'Kind baden | 2026-12-25 | 18:10 | erinnern 0',
    'Erinnerung für morgen um 8 Uhr, Müll rausbringen.':
        'Müll rausbringen | 2026-12-26 | 08:00 | erinnern 0',
    'Eine Erinnerung in 20 Minuten an die Wäsche.':
        'Wäsche | 2026-12-25 | 10:36 | erinnern 0',
    'Erinnerung jeden Dienstag um 20 Uhr Gym': 'Gym | 2 | 20:00 | erinnern 0',
    'Die Küche ist erledigt.': 'erledigt | Küche',
    // Ändern und löschen.
    'Verschieb den Zahnarzt auf Dienstag um 9 Uhr.':
        'verschieben | Zahnarzt | 2026-12-29 | 09:00',
    'Verschiebe Termin Friseur auf morgen':
        'verschieben | Friseur | 2026-12-26 | -',
    'Verleg das Gym auf 19:30 Uhr': 'verschieben | Gym | - | 19:30',
    'Lösche den Termin Zahnarzt.': 'löschen | Zahnarzt',
    // Varianten.
    'Friseur am Dienstag um 9 Uhr 15': 'Friseur | 2026-12-29 | 09:15',
    'Impfung am 3.1. um 10:00': 'Impfung | 2027-01-03 | 10:00',
    'Impfung am Sonntag, den 3. Jänner um 10 Uhr':
        'Impfung | 2027-01-03 | 10:00',
    'Impfung um 10 Uhr am 3.1.': 'Impfung | 2027-01-03 | 10:00',
    'Müll raus morgen um 8.': 'Müll raus | 2026-12-26 | 08:00',
    'übermorgen einkaufen': 'Einkaufen | 2026-12-27 | -',
    'heute Abend Oma anrufen': 'Oma anrufen | 2026-12-25 | abend',
    'morgen früh Brot holen': 'Brot holen | 2026-12-26 | morgen',
    'morgen am Abend um 8 Kino': 'Kino | 2026-12-26 | 20:00',
    'um 14 Uhr Paket holen': 'Paket holen | 2026-12-25 | 14:00',
    'jeden Tag um 7 Tabletten': 'Tabletten | 1,2,3,4,5,6,7 | 07:00',
    'jeden Montag und Donnerstag am Abend Müll raus': 'Müll raus | 1,4 | abend',
    'Erinner mich morgen um 9 an den Zahnarzt':
        'Zahnarzt | 2026-12-26 | 09:00 | erinnern 0',
    'morgen Abendessen kochen': 'Abendessen kochen | 2026-12-26 | -',
  };
  for (final MapEntry(key: text, value: expected) in understood.entries) {
    test('versteht: $text', () => expect(describe(text), expected));
  }

  // Lieber ins Formular als falsch eintragen.
  for (final text in [
    'Zahnarzt',
    'morgen um halb neun Zahnarzt',
    'nächsten Dienstag um 9 Friseur',
    'am Freitag Kino',
    'um 9 Uhr Paket holen',
    'Zahnarzt am 31. Februar',
    'Zahnarzt am Montag, den 3. Jänner',
    'morgen um 25 Uhr Kino',
    'in 3 Tagen Reifen wechseln',
    'erinner mich morgen an die Wäsche',
    'morgen um 8',
    'jede Woche Blumen gießen',
    '',
  ]) {
    test('unsicher: "$text"', () => expect(describe(text), isNull));
  }

  test('"in 20 Minuten" über Mitternacht', () {
    final late = tz.TZDateTime(vienna, 2026, 12, 31, 23, 50);
    final command = parseCommand('erinner mich in 20 Minuten ans Bett', late);
    final Entry(:date, :time) = (command! as CreateCommand).entry;
    expect((date!.iso, time), ('2027-01-01', '00:10'));
  });
}
