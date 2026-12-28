import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'day.dart';
import 'entry.dart';
import 'events.dart';

/// Die einzige Schicht, die Einträge ändert. UI, Voice und Plugins gehen hier
/// durch. Jede Änderung landet in derselben Transaktion im Changelog, danach
/// werden die Listener benachrichtigt.
class EntryActions extends ChangeNotifier {
  EntryActions(this._db);

  final Database _db;

  /// Läuft nach dem Speichern und vor den Listenern, damit die UI schon die
  /// Daten der Plugins sieht.
  Future<void> Function(KernelEvent event)? onEvent;

  static const seedSource = 'seed';

  /// Nach Änderungen von außen (Benachrichtigung, neuer Tag) neu laden.
  void reload() => notifyListeners();

  Future<Entry> createEntry(Entry entry, {required String source}) =>
      _change((txn) async {
        final created = await _create(txn, entry, source);
        return (created, EntryCreated(created));
      });

  /// Legt alle Einträge eines Plans an, oder bei einem Fehler keinen.
  Future<void> importPlan(List<Entry> entries) => _change((txn) async {
    for (final entry in entries) {
      await _create(txn, entry, seedSource);
    }
    return (null, null);
  });

  Future<void> updateEntry(Entry entry, {required String source}) =>
      _changeEntry(entry.id, entry.toRow(), source);

  /// Soft Delete.
  Future<void> deleteEntry(String id, {required String source}) =>
      _changeEntry(id, {'deletedAt': _now()}, source);

  /// Soft Delete für alle Einträge. Verlauf und Plugin-Daten bleiben.
  Future<void> deleteAllEntries({required String source}) => _change((
    txn,
  ) async {
    final now = _now();
    for (final row in await txn.query('entry', where: 'deletedAt IS NULL')) {
      final after = {...row, 'deletedAt': now, 'updatedAt': now};
      await _write(txn, 'entry', row['id']! as String, after, source);
    }
    return (null, null);
  });

  /// Erneutes Abhaken ersetzt nur die Werte.
  Future<void> completeEntry(
    String id,
    Day day, {
    required String source,
    Map<String, Object?> value = const {},
  }) => _change((txn) async {
    final entry = Entry.fromRow(await _activeEntry(txn, id));
    await _upsertForDay(txn, 'completion', id, day, {
      'doneAt': _now(),
      'value': jsonEncode(value),
      'source': source,
    }, source);
    return (null, EntryCompleted(entry, day, value));
  });

  Future<void> uncompleteEntry(String id, Day day, {required String source}) =>
      _change((txn) async {
        final row = await _forDay(txn, 'completion', id, day);
        if (row == null) return (null, null);
        await _write(txn, 'completion', row['id']! as String, null, source);
        final entry = Entry.fromRow((await _find(txn, 'entry', id))!);
        return (null, EntryUncompleted(entry, day));
      });

  /// Lässt einen einzelnen Serientag ausfallen.
  Future<void> skipOccurrence(String id, Day day, {required String source}) =>
      _setException(id, day, null, source);

  /// Verschiebt einen einzelnen Serientag. [day] ist der ursprüngliche Tag.
  Future<void> moveOccurrence(
    String id,
    Day day,
    Day to, {
    required String source,
  }) => _setException(id, day, to, source);

  /// Nimmt die letzte Änderung zurück, mehrmals aufgerufen Schritt für Schritt.
  /// Ein eingespielter Plan bleibt. `false`, wenn nichts mehr da ist.
  /// Mit [rowId] nur, wenn die letzte Änderung genau diese Zeile betraf.
  Future<bool> undoLast({String? rowId}) => _change((txn) async {
    final rows = await txn.query(
      'changelog',
      where: 'source != ?',
      whereArgs: [seedSource],
      orderBy: 'id DESC',
      limit: 1,
    );
    if (rows.isEmpty) return (false, null);
    final change = rows.single;
    if (rowId != null && change['rowId'] != rowId) return (false, null);
    final before = change['before'] as String?;
    await _put(
      txn,
      change['tableName']! as String,
      change['rowId']! as String,
      before == null ? null : jsonDecode(before) as Map<String, Object?>,
    );
    await txn.delete('changelog', where: 'id = ?', whereArgs: [change['id']]);
    return (true, await _undoEvent(txn, change));
  });

  /// Die Zeile, die [undoLast] zurücknehmen würde.
  Future<String?> lastChange() async =>
      (await _db.query(
            'changelog',
            columns: ['rowId'],
            where: 'source != ?',
            whereArgs: [seedSource],
            orderBy: 'id DESC',
            limit: 1,
          )).firstOrNull?['rowId']
          as String?;

  Future<List<Occurrence>> occurrencesOn(Day day) =>
      _db.readTransaction((txn) async {
        final rows = await txn.rawQuery(
          '''
          SELECT e.*, o.day AS occurrenceDay, c.id AS completionId
          FROM (
            SELECT id AS entryId, ?1 AS day FROM entry
            WHERE date = ?1 OR (
              instr(weekdays, ?2) > 0 AND NOT EXISTS (
                SELECT 1 FROM entry_exception x
                WHERE x.entryId = entry.id AND x.day = ?1
              )
            )
            UNION
            SELECT entryId, day FROM entry_exception WHERE movedTo = ?1
          ) o
          JOIN entry e ON e.id = o.entryId AND e.deletedAt IS NULL
          LEFT JOIN completion c ON c.entryId = e.id AND c.day = o.day
          ''',
          [day.iso, '${day.weekday}'],
        );
        final result = [
          for (final row in rows)
            Occurrence(
              entry: Entry.fromRow(row),
              day: Day.parse(row['occurrenceDay']! as String),
              shownOn: day,
              done: row['completionId'] != null,
            ),
        ];
        return result..sort(_byTime);
      });

  static int _byTime(Occurrence a, Occurrence b) {
    String key(Entry e) => e.time ?? e.slot?.sortTime ?? '99:99';
    final byTime = key(a.entry).compareTo(key(b.entry));
    return byTime != 0 ? byTime : a.entry.title.compareTo(b.entry.title);
  }

  /// [action] liefert das Ergebnis und das Event, falls es eines gibt.
  Future<T> _change<T>(
    Future<(T, KernelEvent?)> Function(Transaction txn) action,
  ) async {
    final (result, event) = await _db.transaction(action);
    if (event != null) await onEvent?.call(event);
    notifyListeners();
    return result;
  }

  Future<KernelEvent?> _undoEvent(
    Transaction txn,
    Map<String, Object?> change,
  ) async {
    if (change['tableName'] != 'completion') return null;
    final before = change['before'] as String?;
    final row = jsonDecode(
      before ?? change['after']! as String,
    ) as Map<String, Object?>;
    final day = Day.parse(row['day']! as String);
    final entry = Entry.fromRow(
      (await _find(txn, 'entry', row['entryId']! as String))!,
    );
    if (before == null) return EntryUncompleted(entry, day);
    final value = jsonDecode(row['value']! as String) as Map<String, Object?>;
    return EntryCompleted(entry, day, value);
  }

  Future<Entry> _create(Transaction txn, Entry entry, String source) async {
    final id = entry.id.isEmpty ? newId() : entry.id;
    final now = _now();
    final row = {
      'id': id,
      ...entry.toRow(),
      'source': source,
      'createdAt': now,
      'updatedAt': now,
      'deletedAt': null,
    };
    await _write(txn, 'entry', id, row, source);
    return Entry.fromRow(row);
  }

  Future<void> _changeEntry(
    String id,
    Map<String, Object?> changes,
    String source,
  ) => _change((txn) async {
    final before = await _activeEntry(txn, id);
    await _write(txn, 'entry', id, {
      ...before,
      ...changes,
      'updatedAt': _now(),
    }, source);
    return (null, null);
  });

  Future<void> _setException(String id, Day day, Day? to, String source) =>
      _change((txn) async {
        final entry = Entry.fromRow(await _activeEntry(txn, id));
        if (!entry.weekdays.contains(day.weekday)) {
          throw ArgumentError(
            '${entry.title} findet am ${day.iso} nicht statt',
          );
        }
        await _upsertForDay(txn, 'entry_exception', id, day, {
          'movedTo': to?.iso,
        }, source);
        return (null, null);
      });

  Future<Map<String, Object?>> _activeEntry(Transaction txn, String id) async {
    final row = await _find(txn, 'entry', id);
    if (row == null || row['deletedAt'] != null) {
      throw StateError('Eintrag $id gibt es nicht');
    }
    return row;
  }

  Future<void> _upsertForDay(
    Transaction txn,
    String table,
    String entryId,
    Day day,
    Map<String, Object?> values,
    String source,
  ) async {
    final existing = await _forDay(txn, table, entryId, day);
    // Am Handy und am Desktop dieselbe ID, das Rückgängigmachen braucht sie.
    final id = existing?['id'] as String? ?? '$entryId:${day.iso}';
    await _write(txn, table, id, {
      'id': id,
      'entryId': entryId,
      'day': day.iso,
      ...values,
    }, source);
  }

  Future<Map<String, Object?>?> _forDay(
    Transaction txn,
    String table,
    String entryId,
    Day day,
  ) async => (await txn.query(
    table,
    where: 'entryId = ? AND day = ?',
    whereArgs: [entryId, day.iso],
  )).firstOrNull;

  Future<Map<String, Object?>?> _find(
    Transaction txn,
    String table,
    String id,
  ) async =>
      (await txn.query(table, where: 'id = ?', whereArgs: [id])).firstOrNull;

  Future<void> _write(
    Transaction txn,
    String table,
    String id,
    Map<String, Object?>? after,
    String source,
  ) async {
    final before = await _find(txn, table, id);
    await _put(txn, table, id, after);
    await txn.insert('changelog', {
      'tableName': table,
      'rowId': id,
      'before': before == null ? null : jsonEncode(before),
      'after': after == null ? null : jsonEncode(after),
      'at': _now(),
      'source': source,
    });
  }

  /// Schreibt die Zeile genau so, `null` entfernt sie.
  Future<void> _put(
    Transaction txn,
    String table,
    String id,
    Map<String, Object?>? row,
  ) async {
    if (row == null) {
      await txn.delete(table, where: 'id = ?', whereArgs: [id]);
      return;
    }
    final updated = await txn.update(
      table,
      row,
      where: 'id = ?',
      whereArgs: [id],
    );
    if (updated == 0) await txn.insert(table, row);
  }

  static String _now() => DateTime.now().toUtc().toIso8601String();

  static final _random = Random.secure();

  /// UUID v4.
  static String newId() {
    final b = List.generate(16, (_) => _random.nextInt(256));
    b[6] = b[6] & 0x0f | 0x40;
    b[8] = b[8] & 0x3f | 0x80;
    final hex = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return [
      hex.substring(0, 8),
      hex.substring(8, 12),
      hex.substring(12, 16),
      hex.substring(16, 20),
      hex.substring(20),
    ].join('-');
  }
}
