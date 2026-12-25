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

  factory Day.parse(String iso) {
    final day = Day._fromDate(DateTime.parse('${iso}T00:00:00Z'));
    if (day.iso != iso) throw FormatException('Ungültiger Tag', iso);
    return day;
  }

  factory Day._fromDate(DateTime d) => Day(d.year, d.month, d.day);

  DateTime get _utc => DateTime.parse('${iso}T00:00:00Z');

  /// Montag = 1.
  int get weekday => _utc.weekday;

  Day addDays(int days) => Day._fromDate(_utc.add(Duration(days: days)));

  /// Zeitpunkt von [time] (HH:MM) an diesem Tag in Wien.
  tz.TZDateTime at(String time) {
    final d = _utc;
    final [hour, minute] = time.split(':').map(int.parse).toList();
    return tz.TZDateTime(vienna, d.year, d.month, d.day, hour, minute);
  }
}
