import 'dart:convert';

import 'day.dart';
import 'entry.dart';

/// Liest einen Plan wie `seed/seed.json`. Unbekannte Felder (Punkte) werden
/// überlesen. Bei einem Fehler wird nichts übernommen, die [FormatException]
/// sagt, welcher Eintrag nicht stimmt.
List<Entry> parsePlan(String json) {
  final Object? items;
  try {
    items = jsonDecode(json);
  } on FormatException {
    throw const FormatException('Die Datei ist kein gültiges JSON');
  }
  if (items is! List<Object?> || items.isEmpty) {
    throw const FormatException('Die Datei enthält keine Liste von Einträgen');
  }
  return [for (final (i, item) in items.indexed) _checked(i + 1, item)];
}

Entry _checked(int number, Object? item) {
  final title = item is Map ? item['title'] : null;
  final name = title is String ? 'Eintrag $number ($title)' : 'Eintrag $number';
  try {
    return _entry(item! as Map<String, Object?>);
  } on ArgumentError catch (e) {
    throw FormatException('$name: ${e.message}');
  } on Object {
    throw FormatException('$name: Ein Feld fehlt oder hat einen falschen Wert');
  }
}

Entry _entry(Map<String, Object?> json) {
  final date = json['date'] as String?;
  final slot = json['slot'] as String?;
  final kind = json['kind'] as String?;
  final ref = json['pluginRef'] as Map<String, Object?>?;
  return Entry(
    title: json['title']! as String,
    tag: json['tag'] as String? ?? '',
    kind: kind == null ? EntryKind.task : EntryKind.values.byName(kind),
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
    note: json['note'] as String? ?? '',
  );
}
