import 'package:timezone/timezone.dart' as tz;

import 'day.dart';
import 'entry.dart';
import 'partner.dart';
import 'voice/parser.dart';

/// Quelle im Changelog.
const todoSource = 'whatsapp';

/// "./todo ..." vom [Partner], abgefangen in `WhatsAppListener.kt`.
/// Anders als bei der Sprache geht nichts verloren: Was nicht als Zeitangabe
/// verstanden wird, steht wörtlich bei heute.
Entry parseTodo(String text, tz.TZDateTime now) {
  final entry = parseEntry(text, now);
  return Entry(
    title: entry?.title ?? cleanSpoken(text),
    tag: 'WhatsApp',
    date: entry == null ? Day.fromDate(now) : entry.date,
    weekdays: entry?.weekdays ?? const {},
    time: entry?.time,
    slot: entry?.slot,
    remindMin: entry?.remindMin,
  );
}
