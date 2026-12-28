import 'package:sqflite/sqflite.dart';

import '../store.dart';

/// Ändert sich mit dem Aufbau der Tabellen. Handy und Desktop müssen gleich
/// sein.
const snapshotVersion = 1;

/// So weit zurück kann der Desktop rückgängig machen.
const _undoSteps = 100;

const _kernelTables = ['entry', 'entry_exception', 'completion'];

/// Alles, was der Desktop vom Handy zeigt.
Future<Map<String, Object?>> readSnapshot(Database db, Store store) async => {
  'version': snapshotVersion,
  'tables': await db.readTransaction(
    (txn) async => {
      for (final table in [..._kernelTables, ...await _pluginTables(txn)])
        table: await txn.query(table),
      'changelog': await txn.query(
        'changelog',
        orderBy: 'id DESC',
        limit: _undoSteps,
      ),
    },
  ),
  'settings': {for (final key in Store.shared) key: ?await store.read(key)},
};

/// Ersetzt den Stand hier durch [snapshot]. Wirft [FormatException], wenn das
/// Handy eine andere Version hat.
Future<void> writeSnapshot(Database db, Map<String, Object?> snapshot) async {
  if (snapshot['version'] != snapshotVersion) {
    throw const FormatException(
      'Handy und Desktop haben verschiedene Versionen',
    );
  }
  final tables = (snapshot['tables']! as Map).cast<String, Object?>();
  await db.transaction((txn) async {
    await txn.execute('PRAGMA defer_foreign_keys = ON');
    // Ein hier ausgeschaltetes Modul hat keine Tabellen.
    for (final table in [
      ..._kernelTables,
      'changelog',
      ...await _pluginTables(txn),
    ]) {
      final rows = tables[table];
      if (rows is! List) continue;
      await txn.delete(table);
      final batch = txn.batch();
      for (final row in rows) {
        batch.insert(table, (row as Map).cast());
      }
      await batch.commit(noResult: true);
    }
  });
}

Future<List<String>> _pluginTables(DatabaseExecutor db) async => [
  for (final row in await db.query(
    'sqlite_master',
    columns: ['name'],
    where: r"type = 'table' AND name LIKE 'p\_%' ESCAPE '\'",
  ))
    row['name']! as String,
];
