import 'package:flutter_test/flutter_test.dart';
import 'package:miniclaw/kernel/actions.dart';
import 'package:miniclaw/kernel/database.dart';
import 'package:miniclaw/kernel/day.dart';
import 'package:miniclaw/kernel/entry.dart';
import 'package:miniclaw/kernel/home_screen.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('Widget: nur Offenes, Haken trifft den ursprünglichen Tag', () async {
    final db = await openKernelDatabase(
      databaseFactoryFfi,
      inMemoryDatabasePath,
    );
    addTearDown(db.close);
    final actions = EntryActions(db);
    final tuesday = Day(2027, 1, 5);
    final wednesday = tuesday.addDays(1);
    final gym = await actions.createEntry(
      Entry(title: 'Gym', weekdays: {2}, time: '20:00'),
      source: 'tipp',
    );
    await actions.moveOccurrence(gym.id, tuesday, wednesday, source: 'tipp');

    var data = await homeScreenData(actions, tuesday);
    expect(data, hasLength(14));
    expect(data[tuesday.iso], isEmpty);
    final row = (data[wednesday.iso]! as List<Object?>).single! as Map;
    expect(row['title'], 'Gym');
    expect(row['details'], '20:00 · verschoben von Di');
    final uri = Uri.parse(row['done'] as String);
    expect(uri.queryParameters, {'entry': gym.id, 'day': tuesday.iso});

    await actions.completeEntry(gym.id, tuesday, source: 'tipp');
    data = await homeScreenData(actions, tuesday);
    expect(data[wednesday.iso], isEmpty);
  });
}
