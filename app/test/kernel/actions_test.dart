import 'package:flutter_test/flutter_test.dart';
import 'package:miniclaw/kernel/actions.dart';
import 'package:miniclaw/kernel/database.dart';
import 'package:miniclaw/kernel/day.dart';
import 'package:miniclaw/kernel/entry.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late Database db;
  late EntryActions actions;

  final tuesday = Day(2027, 1, 5);
  final wednesday = tuesday.addDays(1);

  setUp(() async {
    db = await openKernelDatabase(databaseFactoryFfi, inMemoryDatabasePath);
    actions = EntryActions(db);
  });
  tearDown(() => db.close());

  Future<Entry> gym() => actions.createEntry(
    Entry(title: 'Gym', weekdays: {2, 4, 6}, time: '20:00'),
    source: 'tipp',
  );
  Future<List<String>> titles(Day day) async => [
    for (final o in await actions.occurrencesOn(day)) o.entry.title,
  ];

  test('alle Felder überleben Speichern und Laden', () async {
    final entry = Entry(
      title: 'Gym',
      tag: 'training',
      kind: EntryKind.termin,
      weekdays: {6, 2},
      slot: Slot.abend,
      durationMin: 120,
      remindMin: 30,
      pluginRef: (pluginId: 'training', key: 'di'),
      note: 'Tasche',
    );
    await actions.createEntry(entry, source: 'seed');
    final loaded = (await actions.occurrencesOn(tuesday)).single.entry;
    expect(loaded.toRow(), entry.toRow());
  });

  test('ungültige Einträge werden abgelehnt', () {
    expect(() => Entry(title: ' ', date: tuesday), throwsArgumentError);
    expect(() => Entry(title: 'x'), throwsArgumentError);
    expect(
      () => Entry(title: 'x', date: tuesday, weekdays: {1}),
      throwsArgumentError,
    );
    expect(
      () => Entry(title: 'x', date: tuesday, time: '25:00'),
      throwsArgumentError,
    );
    expect(() => Entry(title: 'x', weekdays: {8}), throwsArgumentError);
  });

  test('Serie erscheint nur an ihren Wochentagen', () async {
    await gym();
    final week = [
      for (var i = 0; i < 7; i++)
        (await titles(Day(2027, 1, 4).addDays(i))).length,
    ];
    expect(week, [0, 1, 0, 1, 0, 1, 0]);
  });

  test('Serie am Tag der Zeitumstellung genau einmal', () async {
    await actions.createEntry(
      Entry(title: 'Meal-Prep', weekdays: {7}, time: '14:00'),
      source: 'seed',
    );
    for (final sunday in [Day(2027, 3, 28), Day(2027, 10, 31)]) {
      expect(await titles(sunday.addDays(-1)), isEmpty);
      expect(await titles(sunday), ['Meal-Prep']);
      expect(await titles(sunday.addDays(1)), isEmpty);
    }
  });

  test('sortiert nach Uhrzeit und Tagesabschnitt', () async {
    for (final (title, time, slot) in [
      ('ohne', null, null),
      ('abend', null, Slot.abend),
      ('14:30', '14:30', null),
      ('morgen', null, Slot.morgen),
    ]) {
      await actions.createEntry(
        Entry(title: title, date: tuesday, time: time, slot: slot),
        source: 'tipp',
      );
    }
    expect(await titles(tuesday), ['morgen', '14:30', 'abend', 'ohne']);
  });

  test('einzelnen Serientag auslassen', () async {
    final entry = await gym();
    await actions.skipOccurrence(entry.id, tuesday, source: 'tipp');
    expect(await titles(tuesday), isEmpty);
    expect(await titles(tuesday.addDays(7)), ['Gym']);

    await actions.undoLast();
    expect(await titles(tuesday), ['Gym']);
  });

  test('einzelnen Serientag verschieben und abhaken', () async {
    final entry = await gym();
    await actions.moveOccurrence(entry.id, tuesday, wednesday, source: 'tipp');
    expect(await titles(tuesday), isEmpty);

    final moved = (await actions.occurrencesOn(wednesday)).single;
    expect(moved.day, tuesday);
    await actions.completeEntry(entry.id, moved.day, source: 'tipp');
    expect((await actions.occurrencesOn(wednesday)).single.done, isTrue);
    expect(
      (await actions.occurrencesOn(tuesday.addDays(2))).single.done,
      isFalse,
    );
  });

  test('auf einen anderen Serientag verschoben: beide bleiben', () async {
    final entry = await gym();
    final thursday = tuesday.addDays(2);
    await actions.moveOccurrence(entry.id, tuesday, thursday, source: 'tipp');
    expect(await titles(thursday), ['Gym', 'Gym']);
  });

  test('Ausnahme nur an Tagen, an denen die Serie stattfindet', () async {
    final entry = await gym();
    await expectLater(
      actions.skipOccurrence(entry.id, wednesday, source: 'tipp'),
      throwsArgumentError,
    );
  });

  test('Soft Delete: weg aus der Ansicht, Zeile bleibt', () async {
    final entry = await gym();
    await actions.deleteEntry(entry.id, source: 'tipp');
    expect(await titles(tuesday), isEmpty);
    expect((await db.query('entry')).single['deletedAt'], isNotNull);
    await expectLater(
      actions.completeEntry(entry.id, tuesday, source: 'tipp'),
      throwsStateError,
    );

    await actions.undoLast();
    expect(await titles(tuesday), ['Gym']);
  });

  test('Rückgängig geht Schritt für Schritt bis zum Anfang', () async {
    final entry = await gym();
    await actions.updateEntry(
      Entry(id: entry.id, title: 'Studio', weekdays: {2}),
      source: 'tipp',
    );
    await actions.completeEntry(entry.id, tuesday, source: 'tipp');
    await actions.uncompleteEntry(entry.id, tuesday, source: 'tipp');

    Future<bool> done() async =>
        (await actions.occurrencesOn(tuesday)).single.done;
    expect(await done(), isFalse);
    await actions.undoLast();
    expect(await done(), isTrue);
    await actions.undoLast();
    expect(await done(), isFalse);
    expect(await titles(tuesday), ['Studio']);
    await actions.undoLast();
    expect(await titles(tuesday), ['Gym']);
    expect(await actions.undoLast(), isTrue);
    expect(await db.query('entry'), isEmpty);
    expect(await actions.undoLast(), isFalse);
  });

  test('doppelt abhaken ersetzt die Werte', () async {
    final entry = await gym();
    await actions.completeEntry(entry.id, tuesday, source: 'tipp');
    await actions.completeEntry(
      entry.id,
      tuesday,
      source: 'tipp',
      value: {'kg': 60},
    );
    expect((await db.query('completion')).single['value'], '{"kg":60}');
  });

  test('jede Aktion schreibt genau einen Changelog-Eintrag', () async {
    final entry = await gym();
    await actions.completeEntry(entry.id, tuesday, source: 'voice');
    final log = await db.query('changelog', orderBy: 'id');
    expect(log.map((r) => r['source']), ['tipp', 'voice']);
    expect(log.first['before'], isNull);
  });
}
