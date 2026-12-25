import 'day.dart';

enum EntryKind { task, termin }

/// [sortTime] reiht Einträge ohne Uhrzeit zwischen die mit Uhrzeit ein.
enum Slot {
  morgen('05:00'),
  mittag('11:00'),
  nachmittag('14:00'),
  abend('18:00');

  const Slot(this.sortTime);
  final String sortTime;
}

typedef PluginRef = ({String pluginId, String key});

/// Termin oder Aufgabe. Einmalig mit [date] oder Serie mit [weekdays].
class Entry {
  Entry({
    required this.title,
    this.id = '',
    this.tag = '',
    this.kind = EntryKind.task,
    this.date,
    this.weekdays = const {},
    this.time,
    this.slot,
    this.durationMin,
    this.remindMin,
    this.pluginRef,
    this.note = '',
  }) {
    if (title.trim().isEmpty) throw ArgumentError('Titel fehlt');
    if ((date == null) == weekdays.isEmpty) {
      throw ArgumentError('Genau eines von Datum und Wochentagen angeben');
    }
    if (weekdays.any((d) => d < 1 || d > 7)) {
      throw ArgumentError('Wochentage gehen von 1 bis 7');
    }
    if (time != null && slot != null) {
      throw ArgumentError('Uhrzeit oder Tagesabschnitt, nicht beides');
    }
    if (time != null && !_time.hasMatch(time!)) {
      throw ArgumentError('Uhrzeit muss HH:MM sein');
    }
    if ((durationMin ?? 0) < 0 || (remindMin ?? 0) < 0) {
      throw ArgumentError('Minuten dürfen nicht negativ sein');
    }
  }

  factory Entry.fromRow(Map<String, Object?> row) {
    final date = row['date'] as String?;
    final weekdays = row['weekdays'] as String?;
    final slot = row['slot'] as String?;
    final pluginId = row['pluginId'] as String?;
    return Entry(
      id: row['id']! as String,
      title: row['title']! as String,
      tag: row['tag']! as String,
      kind: EntryKind.values.byName(row['kind']! as String),
      date: date == null ? null : Day.parse(date),
      weekdays: weekdays == null
          ? const {}
          : weekdays.split(',').map(int.parse).toSet(),
      time: row['time'] as String?,
      slot: slot == null ? null : Slot.values.byName(slot),
      durationMin: row['durationMin'] as int?,
      remindMin: row['remindMin'] as int?,
      pluginRef: pluginId == null
          ? null
          : (pluginId: pluginId, key: row['pluginKey']! as String),
      note: row['note']! as String,
    );
  }

  static final _time = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

  /// Leer, solange der Eintrag nicht gespeichert ist.
  final String id;
  final String title;
  final String tag;
  final EntryKind kind;
  final Day? date;
  final Set<int> weekdays;
  final String? time;
  final Slot? slot;
  final int? durationMin;
  final int? remindMin;
  final PluginRef? pluginRef;
  final String note;

  bool get isSeries => weekdays.isNotEmpty;

  Map<String, Object?> toRow() => {
    'title': title.trim(),
    'tag': tag,
    'kind': kind.name,
    'date': date?.iso,
    'weekdays': isSeries ? (weekdays.toList()..sort()).join(',') : null,
    'time': time,
    'slot': slot?.name,
    'durationMin': durationMin,
    'remindMin': remindMin,
    'pluginId': pluginRef?.pluginId,
    'pluginKey': pluginRef?.key,
    'note': note,
  };
}

/// Ein Eintrag an einem konkreten Tag.
class Occurrence {
  const Occurrence({
    required this.entry,
    required this.day,
    required this.shownOn,
    required this.done,
  });

  final Entry entry;

  /// Ursprünglicher Tag. Bleibt beim Verschieben gleich und ist der Schlüssel
  /// fürs Abhaken, Auslassen und Verschieben.
  final Day day;
  final Day shownOn;
  final bool done;
}
