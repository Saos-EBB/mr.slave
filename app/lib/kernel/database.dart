import 'package:sqflite/sqflite.dart';

Future<Database> openKernelDatabase(DatabaseFactory factory, String path) =>
    factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) async {
          for (final statement in _schemaV1) {
            await db.execute(statement);
          }
        },
      ),
    );

/// Die Datenbank der App. Nicht schließen: Android teilt sich eine Verbindung
/// zwischen der App und dem Hintergrund der Benachrichtigungen.
Future<Database> openAppDatabase() async => openKernelDatabase(
  databaseFactory,
  '${await getDatabasesPath()}/miniclaw.db',
);

const _schemaV1 = [
  '''
  CREATE TABLE entry (
    id TEXT PRIMARY KEY,
    title TEXT NOT NULL,
    tag TEXT NOT NULL,
    kind TEXT NOT NULL,
    date TEXT,
    weekdays TEXT,
    time TEXT,
    slot TEXT,
    durationMin INTEGER,
    remindMin INTEGER,
    pluginId TEXT,
    pluginKey TEXT,
    note TEXT NOT NULL,
    source TEXT NOT NULL,
    createdAt TEXT NOT NULL,
    updatedAt TEXT NOT NULL,
    deletedAt TEXT
  )''',
  '''
  CREATE TABLE entry_exception (
    id TEXT PRIMARY KEY,
    entryId TEXT NOT NULL REFERENCES entry(id),
    day TEXT NOT NULL,
    movedTo TEXT,
    UNIQUE (entryId, day)
  )''',
  '''
  CREATE TABLE completion (
    id TEXT PRIMARY KEY,
    entryId TEXT NOT NULL REFERENCES entry(id),
    day TEXT NOT NULL,
    doneAt TEXT NOT NULL,
    value TEXT NOT NULL,
    source TEXT NOT NULL,
    UNIQUE (entryId, day)
  )''',
  '''
  CREATE TABLE changelog (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    tableName TEXT NOT NULL,
    rowId TEXT NOT NULL,
    before TEXT,
    after TEXT,
    at TEXT NOT NULL,
    source TEXT NOT NULL
  )''',
  '''
  CREATE TABLE plugin_state (
    pluginId TEXT PRIMARY KEY,
    enabled INTEGER NOT NULL,
    schemaVersion INTEGER NOT NULL
  )''',
];
