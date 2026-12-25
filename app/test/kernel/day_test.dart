import 'package:flutter_test/flutter_test.dart';
import 'package:miniclaw/kernel/day.dart';

void main() {
  test('ungültige Tage werden abgelehnt', () {
    expect(() => Day.parse('2027-02-30'), throwsFormatException);
    expect(() => Day.parse('morgen'), throwsFormatException);
  });

  // Umstellung: 28.03.2027 und 31.10.2027, beides Sonntage.
  for (final (name, sunday, hoursBetween) in [
    ('März', Day(2027, 3, 28), 23),
    ('Oktober', Day(2027, 10, 31), 25),
  ]) {
    test('Zeitumstellung im $name', () {
      final saturday = sunday.addDays(-1);
      expect(sunday.weekday, 7);
      expect(sunday.addDays(1).weekday, 1);

      final before = saturday.at('20:00');
      final after = sunday.at('20:00');
      expect([before.hour, after.hour], [20, 20]);
      expect(after.difference(before).inHours, hoursBetween);
    });
  }

  test('Tage laufen über beide Umstellungen lückenlos', () {
    var day = Day(2027, 1, 1);
    final seen = <String>{};
    while (day != Day(2028, 1, 1)) {
      expect(seen.add(day.iso), isTrue);
      day = day.addDays(1);
    }
    expect(seen, hasLength(365));
  });
}
