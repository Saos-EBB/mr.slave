import '../actions.dart';
import '../day.dart';
import '../entry.dart';

/// Meldet eine Änderung ans Handy. [local] führt sie hier schon aus.
typedef Mirror = Future<T> Function<T>(
  String op,
  Map<String, Object?> args,
  Future<T> Function() local,
);

/// Einträge am Desktop: Jede Änderung wirkt gleich hier und geht als Befehl
/// ans Handy. Dort liegt der Stand, der gilt.
class RemoteActions extends EntryActions {
  RemoteActions(super.db, this._mirror);

  final Mirror _mirror;

  @override
  Future<Entry> createEntry(Entry entry, {required String source}) {
    // Beide Seiten brauchen dieselbe ID.
    final row = {'id': EntryActions.newId(), ...entry.toRow()};
    return _mirror('create', {
      'entry': row,
      'source': source,
    }, () => super.createEntry(Entry.fromRow(row), source: source));
  }

  @override
  Future<void> importPlan(List<Entry> entries) {
    final rows = [
      for (final entry in entries)
        {'id': EntryActions.newId(), ...entry.toRow()},
    ];
    return _mirror('import', {
      'entries': rows,
    }, () => super.importPlan([for (final row in rows) Entry.fromRow(row)]));
  }

  @override
  Future<void> updateEntry(Entry entry, {required String source}) =>
      _mirror('update', {
        'entry': {'id': entry.id, ...entry.toRow()},
        'source': source,
      }, () => super.updateEntry(entry, source: source));

  @override
  Future<void> deleteEntry(String id, {required String source}) => _mirror(
    'delete',
    {'id': id, 'source': source},
    () => super.deleteEntry(id, source: source),
  );

  @override
  Future<void> deleteAllEntries({required String source}) => _mirror(
    'deleteAll',
    {'source': source},
    () => super.deleteAllEntries(source: source),
  );

  @override
  Future<void> completeEntry(
    String id,
    Day day, {
    required String source,
    Map<String, Object?> value = const {},
  }) => _mirror('complete', {
    'id': id,
    'day': day.iso,
    'value': value,
    'source': source,
  }, () => super.completeEntry(id, day, source: source, value: value));

  @override
  Future<void> uncompleteEntry(String id, Day day, {required String source}) =>
      _mirror('uncomplete', {
        'id': id,
        'day': day.iso,
        'source': source,
      }, () => super.uncompleteEntry(id, day, source: source));

  @override
  Future<void> skipOccurrence(String id, Day day, {required String source}) =>
      _mirror('skip', {
        'id': id,
        'day': day.iso,
        'source': source,
      }, () => super.skipOccurrence(id, day, source: source));

  @override
  Future<void> moveOccurrence(
    String id,
    Day day,
    Day to, {
    required String source,
  }) => _mirror('move', {
    'id': id,
    'day': day.iso,
    'to': to.iso,
    'source': source,
  }, () => super.moveOccurrence(id, day, to, source: source));

  @override
  Future<bool> undoLast({String? rowId}) async {
    final last = await lastChange();
    if (last == null) return false;
    return _mirror('undo', {'rowId': last}, super.undoLast);
  }
}

/// Führt am Handy aus, was [RemoteActions] geschickt hat.
Future<void> runEntryOp(
  EntryActions actions,
  String op,
  Map<String, Object?> args,
) async {
  Entry entry(Object? row) => Entry.fromRow((row! as Map).cast());
  String text(String key) => args[key]! as String;
  Day day(String key) => Day.parse(text(key));
  switch (op) {
    case 'create':
      await actions.createEntry(entry(args['entry']), source: text('source'));
    case 'import':
      await actions.importPlan([
        for (final row in args['entries']! as List) entry(row),
      ]);
    case 'update':
      await actions.updateEntry(entry(args['entry']), source: text('source'));
    case 'delete':
      await actions.deleteEntry(text('id'), source: text('source'));
    case 'deleteAll':
      await actions.deleteAllEntries(source: text('source'));
    case 'complete':
      await actions.completeEntry(
        text('id'),
        day('day'),
        source: text('source'),
        value: (args['value']! as Map).cast(),
      );
    case 'uncomplete':
      await actions.uncompleteEntry(
        text('id'),
        day('day'),
        source: text('source'),
      );
    case 'skip':
      await actions.skipOccurrence(
        text('id'),
        day('day'),
        source: text('source'),
      );
    case 'move':
      await actions.moveOccurrence(
        text('id'),
        day('day'),
        day('to'),
        source: text('source'),
      );
    case 'undo':
      // Am Handy kann inzwischen etwas anderes die letzte Änderung sein.
      if (!await actions.undoLast(rowId: text('rowId'))) {
        throw StateError('Am Handy hat sich inzwischen etwas geändert');
      }
    default:
      throw ArgumentError('Unbekannter Befehl: $op');
  }
}
