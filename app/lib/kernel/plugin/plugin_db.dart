import 'package:sqflite/sqflite.dart';

/// Zugriff auf die eigenen Tabellen eines Plugins, auf keine anderen.
class PluginDb {
  PluginDb(Database db, String pluginId) : this._(db, db, pluginId);

  PluginDb._(this._db, this._executor, this._pluginId);

  final Database _db;
  final DatabaseExecutor _executor;
  final String _pluginId;

  Future<T> transaction<T>(Future<T> Function(PluginDb db) action) =>
      _db.transaction((txn) => action(PluginDb._(_db, txn, _pluginId)));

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
  Future<int> insert(String table, Map<String, Object?> row) =>
      _executor.insert(_own(table), row);

  Future<void> delete(
    String table, {
    required String where,
    required List<Object?> whereArgs,
  }) => _executor.delete(_own(table), where: where, whereArgs: whereArgs);

  String _own(String table) {
    if (!RegExp('^p_${_pluginId}_[a-z_]+\$').hasMatch(table)) {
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
