import 'dart:convert';

import 'day.dart';
import 'entry.dart';

/// Liest `seed.json`. Felder, die der Kernel nicht kennt (Punkte), bleiben
/// dort liegen, bis ein Plugin sie braucht.
List<Entry> parseSeed(String json) => [
  for (final item
      in (jsonDecode(json) as List<Object?>).cast<Map<String, Object?>>())
    _entry(item),
];

Entry _entry(Map<String, Object?> json) {
  final date = json['date'] as String?;
  final slot = json['slot'] as String?;
  final ref = json['pluginRef'] as Map<String, Object?>?;
  return Entry(
    title: json['title']! as String,
    tag: json['tag'] as String? ?? '',
    date: date == null ? null : Day.parse(date),
    weekdays: (json['weekdays'] as List<Object?>? ?? const [])
        .cast<int>()
        .toSet(),
    time: json['time'] as String?,
    slot: slot == null ? null : Slot.values.byName(slot),
    durationMin: json['durationMin'] as int?,
    remindMin: json['remindMin'] as int?,
    pluginRef: ref == null
        ? null
        : (pluginId: ref['pluginId']! as String, key: ref['key']! as String),
  );
}
