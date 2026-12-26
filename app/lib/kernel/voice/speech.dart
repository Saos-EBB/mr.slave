import 'package:timezone/timezone.dart' as tz;

import '../day.dart';
import '../entry.dart';
import '../ui/labels.dart';

const _monthNames = [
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

/// "Eingetragen: Zahnarzt, Dienstag 14 Uhr".
String createdText(Entry entry, Day today) =>
    'Eingetragen: ${whenText(entry, today)}';

/// "Zahnarzt, Dienstag 14 Uhr".
String whenText(Entry entry, Day today) {
  final when = [
    if (entry.isSeries)
      _series(entry.weekdays)
    else
      dayText(entry.date!, today),
    ?_time(entry),
  ].join(' ');
  return '${entry.title}, $when';
}

/// "14 Uhr: Zahnarzt".
String entryText(Entry entry) => [?_time(entry), entry.title].join(': ');

/// Was heute noch offen ist.
String todayText(List<Occurrence> occurrences) {
  final open = [
    for (final o in occurrences)
      if (!o.done) entryText(o.entry),
  ];
  return open.isEmpty
      ? 'Für heute ist alles erledigt.'
      : 'Heute noch: ${open.join('. ')}.';
}

/// Datum, Uhrzeit und Termine, damit die KI Fragen dazu beantworten kann.
String agendaText(tz.TZDateTime now, Map<Day, List<Occurrence>> days) {
  String date(Day day) =>
      '${weekdayName(day.weekday)}, ${day.utc.day}. '
      '${_monthNames[day.utc.month - 1]}';
  // Ausgeschriebene Zeiten ("14 Uhr 30") gibt das Modell falsch wieder.
  String item(Occurrence o) => [
    if (o.entry.time case final time?) '$time Uhr' else ?_time(o.entry),
    o.entry.title,
    if (o.done) '(erledigt)',
  ].join(' ');
  final minute = '${now.minute}'.padLeft(2, '0');
  final today = Day.fromDate(now);
  return [
    'Jetzt ist ${date(today)} ${now.year}, ${now.hour}:$minute Uhr.',
    'Kalender:',
    for (final MapEntry(key: day, value: items) in days.entries)
      '- ${date(day)}${switch (dayText(day, today)) {
        final near && ('heute' || 'morgen') => ' ($near)',
        _ => '',
      }}: ${items.isEmpty ? 'nichts' : items.map(item).join('; ')}',
  ].join('\n');
}

String dayText(Day day, Day today) {
  final distance = day.utc.difference(today.utc).inDays;
  if (distance == 0) return 'heute';
  if (distance == 1) return 'morgen';
  final weekday = weekdayName(day.weekday);
  return distance < 7
      ? weekday
      : '$weekday, ${day.utc.day}. ${_monthNames[day.utc.month - 1]}';
}

String _series(Set<int> weekdays) => weekdays.length == 7
    ? 'jeden Tag'
    : 'jeden ${(weekdays.toList()..sort()).map(weekdayName).join(' und ')}';

String? _time(Entry entry) {
  if (entry.slot case final slot?) return slotLabel(slot);
  if (entry.time case final time?) {
    final [hour, minute] = time.split(':').map(int.parse).toList();
    return minute == 0 ? '$hour Uhr' : '$hour Uhr $minute';
  }
  return null;
}
