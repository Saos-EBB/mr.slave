import 'package:flutter_test/flutter_test.dart';
import 'package:miniclaw/kernel/actions.dart';
import 'package:miniclaw/kernel/database.dart';
import 'package:miniclaw/kernel/day.dart';
import 'package:miniclaw/kernel/entry.dart';
import 'package:miniclaw/kernel/reminder_plan.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late Database db;
  late EntryActions actions;
  late Entry gym;

  final tuesday = Day(2027, 1, 5);
  final noon = tuesday.at('12:00');

  setUp(() async {
    db = await openKernelDatabase(databaseFactoryFfi, inMemoryDatabasePath);
    actions = EntryActions(db);
    gym = await actions.createEntry(
      Entry(title: 'Gym', weekdays: {2, 4, 6}, time: '20:00', remindMin: 30),
      source: 'tipp',
    );
  });
  tearDown(() => db.close());

  Future<List<String>> times([Day? from]) async {
    final plan = await planReminders(actions, (from ?? tuesday).at('12:00'));
    return [
      for (final r in plan.wanted.values)
        r.at.toIso8601String().substring(0, 16),
    ];
  }

  test('plant 14 Tage voraus, 30 min vorher', () async {
    final all = await times();
    expect(all, hasLength(6));
    expect(all.first, '2027-01-05T19:30');
  });

  test('ohne Uhrzeit oder Erinnerung klingelt nichts', () async {
    await actions.deleteEntry(gym.id, source: 'tipp');
    await actions.createEntry(
      Entry(title: 'Gassi', date: tuesday, slot: Slot.abend, remindMin: 5),
      source: 'tipp',
    );
    await actions.createEntry(
      Entry(title: 'Projekt', date: tuesday, time: '14:00'),
      source: 'tipp',
    );
    expect(await times(), isEmpty);
  });

  test('erledigt, ausgelassen, verschoben', () async {
    await actions.completeEntry(gym.id, tuesday, source: 'tipp');
    await actions.skipOccurrence(gym.id, tuesday.addDays(2), source: 'tipp');
    await actions.moveOccurrence(
      gym.id,
      tuesday.addDays(4),
      tuesday.addDays(5),
      source: 'tipp',
    );
    expect((await times()).take(2), ['2027-01-10T19:30', '2027-01-12T19:30']);
  });

  test('bleibt über die Zeitumstellung bei 19:30', () async {
    final all = await times(Day(2027, 3, 26));
    expect(all.map((t) => t.substring(11)).toSet(), {'19:30'});
  });

  test('zweiter Abgleich ändert nichts, neue Uhrzeit plant neu', () async {
    var plan = await planReminders(actions, noon);
    final pending = {for (final r in plan.wanted.values) r.id: r.payload};
    var diff = reconcile(plan, pending);
    expect(diff.cancel, isEmpty);
    expect(diff.schedule, isEmpty);

    await actions.updateEntry(
      Entry(
        id: gym.id,
        title: 'Gym',
        weekdays: {2},
        time: '19:00',
        remindMin: 30,
      ),
      source: 'tipp',
    );
    plan = await planReminders(actions, noon);
    diff = reconcile(plan, pending);
    expect(diff.schedule, hasLength(2));
    expect(diff.cancel, hasLength(4));
  });

  test('"10 min später" bleibt, bis abgehakt ist', () async {
    final late = tuesday.at('19:45');
    final original = (await planReminders(actions, noon)).wanted.values.first;
    final snoozed = original.snoozeUntil(late.add(const Duration(minutes: 10)));
    final pending = {snoozed.id: snoozed.payload};
    expect(snoozed.id, original.id);

    var diff = reconcile(await planReminders(actions, late), pending);
    expect(diff.cancel, isEmpty);
    await actions.completeEntry(gym.id, tuesday, source: 'tipp');
    diff = reconcile(await planReminders(actions, late), pending);
    expect(diff.cancel, {snoozed.id});
  });
}
