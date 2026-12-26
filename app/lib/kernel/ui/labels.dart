import '../day.dart';
import '../entry.dart';

const weekdayShort = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];
const _weekdayLong = [
  'Montag',
  'Dienstag',
  'Mittwoch',
  'Donnerstag',
  'Freitag',
  'Samstag',
  'Sonntag',
];

const _months = [
  'Jänner',
  'Februar',
  'März',
  'April',
  'Mai',
  'Juni',
  'Juli',
  'August',
  'September',
  'Oktober',
  'November',
  'Dezember',
];

String monthLabel(Day day) => '${_months[day.utc.month - 1]} ${day.utc.year}';

String weekdayName(int weekday) => _weekdayLong[weekday - 1];

String dayLabel(Day day) => '${weekdayName(day.weekday)}, ${shortDate(day)}';

String shortDate(Day day) => '${day.utc.day}.${day.utc.month}.';

String slotLabel(Slot slot) => switch (slot) {
  Slot.morgen => 'Morgen',
  Slot.mittag => 'Mittag',
  Slot.nachmittag => 'Nachmittag',
  Slot.abend => 'Abend',
};

String occurrenceDetails(Occurrence o) {
  final entry = o.entry;
  return [
    ?entry.time,
    if (entry.slot case final slot?) slotLabel(slot),
    if (entry.durationMin case final min?) '$min min',
    if (entry.tag.isNotEmpty) entry.tag,
    if (o.shownOn != o.day) 'verschoben von ${weekdayShort[o.day.weekday - 1]}',
  ].join(' · ');
}
