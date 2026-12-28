import 'package:sqflite/sqflite.dart';

/// Meldet am Desktop, was ein Modul selbst schreibt.
typedef PluginMirror = Future<int> Function(
  String op,
  Map<String, Object?> args,
  Future<int> Function() local,
);

/// Zugriff auf die eigenen Tabellen eines Plugins, auf keine anderen.
class PluginDb {
  PluginDb(Database db, String pluginId, {PluginMirror? mirror})
    : this._(db, db, pluginId, mirror);

  PluginDb._(this._db, this._executor, this._pluginId, this._mirror);

  final Database _db;
  final DatabaseExecutor _executor;
  final String _pluginId;
  final PluginMirror? _mirror;

  Future<T> transaction<T>(Future<T> Function(PluginDb db) action) => _db
      .transaction((txn) => action(PluginDb._(_db, txn, _pluginId, _mirror)));

  Future<List<Map<String, Object?>>> query(
    String table, {
    String? where,
    List<Object?>? whereArgs,
    String? orderBy,
    int? limit,
  }) => _executor.query(
    _own(table),
    where: where,
    whereArgs: whereArgs,
    orderBy: orderBy,
    limit: limit,
  );

  /// Gibt die ID der neuen Zeile zurück.
  Future<int> insert(String table, Map<String, Object?> row) {
    final mirror = _mirror;
    if (mirror == null) return _executor.insert(_own(table), row);
    // Beide Seiten brauchen dieselbe ID, und neuere müssen größer sein.
    final full = {'id': DateTime.now().microsecondsSinceEpoch, ...row};
    return mirror('insert', {
      'plugin': _pluginId,
      'table': _own(table),
      'row': full,
    }, () => _executor.insert(table, full));
  }

  Future<void> delete(
    String table, {
    required String where,
    required List<Object?> whereArgs,
  }) {
    Future<int> local() =>
        _executor.delete(_own(table), where: where, whereArgs: whereArgs);
    return _mirror?.call('remove', {
          'plugin': _pluginId,
          'table': _own(table),
          'where': where,
          'whereArgs': whereArgs,
        }, local) ??
        local();
  }

  /// Führt am Handy aus, was ein Modul am Desktop geschrieben hat.
  static Future<void> replay(
    Database db,
    String op,
    Map<String, Object?> args,
  ) async {
    final own = PluginDb(db, args['plugin']! as String);
    final table = args['table']! as String;
    switch (op) {
      case 'insert':
        await own.insert(table, (args['row']! as Map).cast());
      case 'remove':
        await own.delete(
          table,
          where: args['where']! as String,
          whereArgs: args['whereArgs']! as List,
        );
    }
  }

  String _own(String table) {
    if (!RegExp('^p_${RegExp.escape(_pluginId)}_[a-z_]+\$').hasMatch(table)) {
      throw ArgumentError('Plugin $_pluginId darf nicht an $table');
    }
    return table;
  }
}

/// Lässt in Migrationen nur Anweisungen an den eigenen Tabellen zu.
void checkMigration(String pluginId, String statement) {
  final own = RegExp(
    '^\\s*(CREATE TABLE|ALTER TABLE|CREATE INDEX \\w+ ON)\\s+p_${pluginId}_',
  );
  if (!own.hasMatch(statement)) {
    throw ArgumentError('Plugin $pluginId: Migration nicht erlaubt');
  }
}
