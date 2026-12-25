import 'dart:convert';

import 'package:timezone/timezone.dart' as tz;

import 'actions.dart';
import 'day.dart';
import 'entry.dart';

/// Eine Benachrichtigung zu einem Eintrag an einem Tag. [payload] enthält alles,
/// daran lässt sich erkennen, ob eine geplante Erinnerung noch stimmt.
class Reminder {
  const Reminder({
    required this.entryId,
    required this.day,
    required this.title,
    required this.body,
    required this.at,
    this.snoozed = false,
  });

  factory Reminder.fromPayload(String payload) {
    final json = jsonDecode(payload) as Map<String, Object?>;
    return Reminder(
      entryId: json['entryId']! as String,
      day: Day.parse(json['day']! as String),
      title: json['title']! as String,
      body: json['body']! as String,
      at: tz.TZDateTime.parse(vienna, json['at']! as String),
      snoozed: json['snoozed']! as bool,
    );
  }

  final String entryId;
  final Day day;
  final String title;
  final String body;
  final tz.TZDateTime at;
  final bool snoozed;

  int get id => reminderId(entryId, day);

  String get payload => jsonEncode({
    'entryId': entryId,
    'day': day.iso,
    'title': title,
    'body': body,
    'at': at.toUtc().toIso8601String(),
    'snoozed': snoozed,
  });

  Reminder snoozeUntil(tz.TZDateTime until) => Reminder(
    entryId: entryId,
    day: day,
    title: title,
    body: body,
    at: until,
    snoozed: true,
  );
}

/// FNV-1a auf 31 Bit. `hashCode` ist zwischen App-Starts nicht garantiert gleich.
int reminderId(String entryId, Day day) {
  var hash = 0x811c9dc5;
  for (final unit in '$entryId|${day.iso}'.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return hash & 0x7fffffff;
}

/// Was in den nächsten Tagen klingeln soll ([wanted]) und welche Tage noch offen
/// sind ([openIds], auch ohne Erinnerung oder schon vorbei).
typedef ReminderPlan = ({Map<int, Reminder> wanted, Set<int> openIds});

/// Samsung erlaubt 500 Alarme pro App, 14 Tage bleiben weit darunter.
const _daysAhead = 14;

Future<ReminderPlan> planReminders(
  EntryActions actions,
  tz.TZDateTime now,
) async {
  final wanted = <int, Reminder>{};
  final openIds = <int>{};
  final today = Day.fromDate(now);
  // Ab gestern, damit "10 min später" über Mitternacht hält.
  for (var i = -1; i < _daysAhead; i++) {
    for (final o in await actions.occurrencesOn(today.addDays(i))) {
      if (o.done) continue;
      final id = reminderId(o.entry.id, o.day);
      openIds.add(id);
      final reminder = _reminder(o);
      if (reminder != null && reminder.at.isAfter(now)) wanted[id] = reminder;
    }
  }
  return (wanted: wanted, openIds: openIds);
}

Reminder? _reminder(Occurrence o) {
  final Entry(:time, :remindMin, :durationMin) = o.entry;
  if (time == null || remindMin == null) return null;
  return Reminder(
    entryId: o.entry.id,
    day: o.day,
    title: o.entry.title,
    body: ['um $time', if (durationMin != null) '$durationMin min'].join(' · '),
    at: o.shownOn.at(time).subtract(Duration(minutes: remindMin)),
  );
}

/// Vergleicht den Plan mit den schon geplanten Benachrichtigungen
/// ([pending]: ID zu Payload). Verschobene bleiben, solange der Tag offen ist.
({Set<int> cancel, List<Reminder> schedule}) reconcile(
  ReminderPlan plan,
  Map<int, String> pending,
) {
  bool snoozedAndOpen(int id) =>
      plan.openIds.contains(id) && Reminder.fromPayload(pending[id]!).snoozed;
  return (
    cancel: {
      for (final id in pending.keys)
        if (!plan.wanted.containsKey(id) && !snoozedAndOpen(id)) id,
    },
    schedule: [
      for (final MapEntry(key: id, value: reminder) in plan.wanted.entries)
        if (pending[id] != reminder.payload) reminder,
    ],
  );
}
