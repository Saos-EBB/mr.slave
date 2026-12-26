import 'package:flutter_test/flutter_test.dart';
import 'package:miniclaw/kernel/day.dart';
import 'package:miniclaw/kernel/todo_inbox.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  // Samstag, 26.12.2026, 13:00.
  final now = tz.TZDateTime(vienna, 2026, 12, 26, 13);

  const todos = {
    'Milch kaufen': 'Milch kaufen | 2026-12-26 | -',
    '"Milch kaufen"': 'Milch kaufen | 2026-12-26 | -',
    'Milch\nund Brot': 'Milch und Brot | 2026-12-26 | -',
    'morgen um 17 Uhr Kind abholen': 'Kind abholen | 2026-12-27 | 17:00',
    'am Abend Müll raus': 'Müll raus | 2026-12-26 | abend',
    'jeden Dienstag Blumen gießen': 'Blumen gießen | 2 | -',
    'erinner mich um 18 Uhr an die Wäsche':
        'Wäsche | 2026-12-26 | 18:00 | erinnern 0',
    // Unklare Zeit: wörtlich, nicht verwerfen.
    'nächste Woche Oma anrufen': 'nächste Woche Oma anrufen | 2026-12-26 | -',
    'um 8 Uhr Müll': 'um 8 Uhr Müll | 2026-12-26 | -',
    // Befehle ändern keine fremden Einträge.
    'Lösche Gym': 'Lösche Gym | 2026-12-26 | -',
    'Küche erledigt': 'Küche erledigt | 2026-12-26 | -',
  };
  todos.forEach((text, expected) {
    test('./todo $text', () {
      final e = parseTodo(text, now);
      expect(
        [
          e.title,
          e.date?.iso ?? e.weekdays.join(','),
          e.time ?? e.slot?.name ?? '-',
          if (e.remindMin case final min?) 'erinnern $min',
        ].join(' | '),
        expected,
      );
      expect(e.tag, 'WhatsApp');
    });
  });
}
