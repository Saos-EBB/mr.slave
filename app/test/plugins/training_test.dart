import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miniclaw/kernel/actions.dart';
import 'package:miniclaw/kernel/database.dart';
import 'package:miniclaw/kernel/day.dart';
import 'package:miniclaw/kernel/entry.dart';
import 'package:miniclaw/kernel/events.dart';
import 'package:miniclaw/kernel/plugin/plugin.dart';
import 'package:miniclaw/kernel/plugin/plugin_host.dart';
import 'package:miniclaw/plugins/training/training_plugin.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Broken extends MiniclawPlugin {
  _Broken([this.migrations = const []]);

  @override
  final List<Migration> migrations;

  @override
  String get id => 'kaputt';

  @override
  String get name => 'Kaputt';

  @override
  Future<void> onEvent(KernelEvent event, PluginContext context) =>
      context.db.query('entry');
}

void main() {
  sqfliteFfiInit();
  late Database db;
  late EntryActions actions;
  late PluginHost host;
  late Entry gym;
  final training = TrainingPlugin();
  final tuesday = Day(2027, 1, 5);
  const latzug = {'Latzug.kg': 50.0, 'Latzug.reps': 12};

  setUp(() async {
    db = await openKernelDatabase(databaseFactoryFfi, inMemoryDatabasePath);
    actions = EntryActions(db);
    host = await PluginHost.start(db, actions, [training]);
    gym = await actions.createEntry(
      Entry(
        title: 'Gym',
        weekdays: {2, 4, 6},
        pluginRef: (pluginId: 'training', key: 'gym'),
      ),
      source: 'tipp',
    );
  });
  tearDown(() => db.close());

  Future<List<Map<String, Object?>>> sets() => db.query(setTable);
  final thursday = tuesday.addDays(2);

  test('verschobener Tag behält seinen Plan', () async {
    await actions.moveOccurrence(
      gym.id,
      tuesday,
      tuesday.addDays(1),
      source: 'tipp',
    );
    final moved = (await actions.occurrencesOn(tuesday.addDays(1))).single;
    expect(
      training.completionFields(moved).first.key,
      startsWith('Schrägbankdrücken Kurzhantel'),
    );
  });

  test('erneut abhaken ersetzt, Rückgängig stellt wieder her', () async {
    await actions.completeEntry(
      gym.id,
      thursday,
      source: 'tipp',
      value: latzug,
    );
    await actions.completeEntry(
      gym.id,
      thursday,
      source: 'tipp',
      value: {'Latzug.kg': 55.0},
    );
    expect((await sets()).single['kg'], 55);
    await actions.undoLast();
    expect((await sets()).single['kg'], 50);
    await actions.uncompleteEntry(gym.id, thursday, source: 'tipp');
    expect(await sets(), isEmpty);
    await actions.undoLast();
    expect((await sets()).single['reps'], 12);
  });

  test('aus und wieder an: Daten bleiben, Migration läuft einmal', () async {
    await actions.completeEntry(
      gym.id,
      thursday,
      source: 'tipp',
      value: latzug,
    );
    await host.setEnabled(training, false);
    final restarted = await PluginHost.start(db, actions, [training]);
    expect(restarted.active, isEmpty);
    await restarted.setEnabled(training, true);
    expect(await sets(), hasLength(1));
  });

  test('Plugin kommt nicht an fremde Tabellen, Kernel läuft weiter', () async {
    final errors = <FlutterErrorDetails>[];
    final original = FlutterError.onError;
    FlutterError.onError = errors.add;
    addTearDown(() => FlutterError.onError = original);

    await PluginHost.start(db, actions, [_Broken(), training]);
    await actions.completeEntry(
      gym.id,
      thursday,
      source: 'tipp',
      value: latzug,
    );
    expect(errors.single.exception, isArgumentError);
    expect(await sets(), hasLength(1));
  });

  test('Migration an fremden Tabellen wird abgelehnt', () async {
    await expectLater(
      PluginHost.start(db, actions, [
        _Broken([
          ['DROP TABLE entry'],
        ]),
      ]),
      throwsArgumentError,
    );
    expect(await db.query('entry'), hasLength(1));
  });
}
