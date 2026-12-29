import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../actions.dart';
import '../entry.dart';
import '../events.dart';
import '../voice/voice.dart';
import 'plugin.dart';
import 'plugin_db.dart';

/// Registry und Event-Bus: kennt die eingebauten Plugins, schaltet sie an und
/// aus und verteilt Events an die aktiven.
class PluginHost extends ChangeNotifier {
  PluginHost._(this._db, this._actions, this.plugins, this._mirror);

  final Database _db;
  final EntryActions _actions;
  final List<MiniclawPlugin> plugins;
  final PluginMirror? _mirror;
  final _enabled = <String>{};

  static Future<PluginHost> start(
    Database db,
    EntryActions actions,
    List<MiniclawPlugin> plugins, {
    PluginMirror? mirror,
  }) async {
    final host = PluginHost._(db, actions, plugins, mirror);
    final states = {
      for (final row in await db.query('plugin_state')) row['pluginId']: row,
    };
    for (final plugin in plugins) {
      // Neue Plugins sind an.
      if (states[plugin.id]?['enabled'] != 0) await host._enable(plugin);
    }
    actions.onEvent = host._dispatch;
    return host;
  }

  List<MiniclawPlugin> get active => [
    for (final plugin in plugins)
      if (isEnabled(plugin)) plugin,
  ];

  bool isEnabled(MiniclawPlugin plugin) => _enabled.contains(plugin.id);

  /// Ausschalten lässt die Daten des Plugins liegen.
  Future<void> setEnabled(MiniclawPlugin plugin, bool enabled) async {
    if (enabled) {
      await _enable(plugin);
    } else {
      await _db.update(
        'plugin_state',
        {'enabled': 0},
        where: 'pluginId = ?',
        whereArgs: [plugin.id],
      );
      _enabled.remove(plugin.id);
    }
    notifyListeners();
  }

  PluginContext contextFor(MiniclawPlugin plugin, {QuestionAnswering? ai}) =>
      _context(plugin, ai: ai, mirror: _mirror);

  PluginContext _context(
    MiniclawPlugin plugin, {
    QuestionAnswering? ai,
    PluginMirror? mirror,
  }) => PluginContext(
    ai: ai,
    entries: PluginEntries(_actions, plugin.id),
    db: PluginDb(_db, plugin.id, mirror: mirror),
    changes: _actions,
  );

  VoiceCorrector? get corrector =>
      active.map((plugin) => plugin.corrector).nonNulls.firstOrNull;

  List<CompletionField> completionFields(Occurrence occurrence) => [
    for (final plugin in active) ...plugin.completionFields(occurrence),
  ];

  Future<void> _enable(MiniclawPlugin plugin) async {
    await _db.transaction((txn) async {
      final rows = await txn.query(
        'plugin_state',
        where: 'pluginId = ?',
        whereArgs: [plugin.id],
      );
      final done = rows.isEmpty ? 0 : rows.single['schemaVersion']! as int;
      for (final migration in plugin.migrations.skip(done)) {
        for (final statement in migration) {
          checkMigration(plugin.id, statement);
          await txn.execute(statement);
        }
      }
      await txn.insert('plugin_state', {
        'pluginId': plugin.id,
        'enabled': 1,
        'schemaVersion': plugin.migrations.length,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
    _enabled.add(plugin.id);
  }

  /// Was die aktiven Plugins zum Bericht beitragen.
  Future<List<ReportPart>> report(QuestionAnswering? ai) async {
    final parts = <ReportPart>[];
    await _each(
      (plugin) async =>
          parts.addAll(await plugin.report(contextFor(plugin, ai: ai))),
    );
    return parts;
  }

  Future<void> _dispatch(KernelEvent event) =>
      // Dasselbe Ereignis gibt es auch am Handy, also hier nichts melden.
      _each((plugin) => plugin.onEvent(event, _context(plugin)));

  /// Ein kaputtes Plugin darf den Kernel nicht aufhalten.
  Future<void> _each(Future<void> Function(MiniclawPlugin plugin) run) async {
    for (final plugin in active) {
      try {
        await run(plugin);
      } catch (error, stack) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'Plugin ${plugin.id}',
          ),
        );
      }
    }
  }
}
