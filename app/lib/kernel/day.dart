import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

final tz.Location vienna = () {
  tzdata.initializeTimeZones();
  return tz.getLocation('Europe/Vienna');
}();

/// Kalendertag als YYYY-MM-DD. Rechnet in UTC, damit die Sommerzeit keinen
/// Tag verschluckt oder verdoppelt.
extension type const Day._(String iso) {
  factory Day(int year, int month, int day) =>
      Day._(DateTime.utc(year, month, day).toIso8601String().substring(0, 10));

  factory Day.today() => Day.fromDate(tz.TZDateTime.now(vienna));

  factory Day.parse(String iso) {
    final day = Day.fromDate(DateTime.parse('${iso}T00:00:00Z'));
    if (day.iso != iso) throw FormatException('Ungültiger Tag', iso);
    return day;
  }

  /// Nimmt nur Jahr, Monat und Tag, so wie sie in [d] stehen.
  factory Day.fromDate(DateTime d) => Day(d.year, d.month, d.day);

  DateTime get utc => DateTime.parse('${iso}T00:00:00Z');

  /// Montag = 1.
  int get weekday => utc.weekday;

  Day addDays(int days) => Day.fromDate(utc.add(Duration(days: days)));

  Day get firstOfMonth => Day(utc.year, utc.month, 1);

  /// Der Erste des Monats [months] weiter.
  Day addMonths(int months) => Day(utc.year, utc.month + months, 1);

  /// Zeitpunkt von [time] (HH:MM) an diesem Tag in Wien.
  tz.TZDateTime at(String time) {
    final d = utc;
    final [hour, minute] = time.split(':').map(int.parse).toList();
    return tz.TZDateTime(vienna, d.year, d.month, d.day, hour, minute);
  }
}
