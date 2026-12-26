import 'package:flutter/widgets.dart';

import '../../kernel/day.dart';
import '../../kernel/entry.dart';
import '../../kernel/events.dart';
import '../../kernel/plugin/plugin.dart';
import '../../kernel/plugin/plugin_db.dart';
import 'plan.dart';
import 'training_tab.dart';

const setTable = 'p_training_set';
const cardioTable = 'p_training_cardio';

/// Werte des letzten Satzes pro Übung und Cardio nach Minuten und Intensität.
class TrainingPlugin extends MiniclawPlugin {
  static const _cardioMinutes = 'cardio.min';
  static const _cardioIntensity = 'cardio.intensity';

  @override
  String get id => 'training';

  @override
  String get name => 'Training';

  @override
  List<Migration> get migrations => const [
    [
      '''
      CREATE TABLE p_training_set (
        id INTEGER PRIMARY KEY,
        entryId TEXT NOT NULL,
        day TEXT NOT NULL,
        exercise TEXT NOT NULL,
        kg REAL,
        reps INTEGER
      )''',
      '''
      CREATE TABLE p_training_cardio (
        id INTEGER PRIMARY KEY,
        entryId TEXT NOT NULL,
        day TEXT NOT NULL,
        minutes INTEGER,
        intensity INTEGER
      )''',
    ],
  ];

  @override
  Widget buildTab(PluginContext context) => TrainingTab(context: context);

  @override
  List<CompletionField> completionFields(Occurrence occurrence) {
    if (occurrence.entry.pluginRef?.pluginId != id) return const [];
    final exercises = trainingPlan[occurrence.day.weekday]?.exercises ?? [];
    return [
      for (final e in exercises) ...[
        CompletionField(
          key: _kg(e),
          group: '${e.name} · ${e.sets} x ${e.reps}',
          label: 'kg',
          decimal: true,
        ),
        CompletionField(
          key: _reps(e),
          group: '${e.name} · ${e.sets} x ${e.reps}',
          label: 'Wdh',
        ),
      ],
      const CompletionField(
        key: _cardioMinutes,
        group: 'Cardio',
        label: 'Minuten',
      ),
      const CompletionField(
        key: _cardioIntensity,
        group: 'Cardio',
        label: 'Intensität 1-10',
        min: 1,
        max: 10,
      ),
    ];
  }

  @override
  List<VoicePattern> get voicePatterns => [
    VoicePattern(
      RegExp(
        r'^training[,:]? (.+?),? (\d+) ?(?:mal|x) ?(\d+) mit '
        r'(\d+(?:[.,]\d+)?)(?: ?(?:kg|kilo|kilogramm))?$',
        caseSensitive: false,
      ),
      _logSet,
    ),
  ];

  /// "Training Bankdrücken 3 mal 8 mit 60". Gespeichert werden wie beim Abhaken
  /// nur kg und Wiederholungen.
  Future<VoiceReply> _logSet(RegExpMatch m, PluginContext context) async {
    final spoken = m[1]!;
    final exercise = trainingPlan.values
        .expand((day) => day.exercises)
        .map((e) => e.name)
        .firstWhere(
          (name) => name.toLowerCase() == spoken.toLowerCase(),
          orElse: () => spoken,
        );
    final id = await context.db.insert(setTable, {
      'entryId': '',
      'day': Day.today().iso,
      'exercise': exercise,
      'kg': double.parse(m[4]!.replaceAll(',', '.')),
      'reps': int.parse(m[3]!),
    });
    return (
      message: 'Training: $exercise, ${m[2]} mal ${m[3]} mit ${m[4]} Kilo',
      undo: () => context.db.delete(setTable, where: 'id = ?', whereArgs: [id]),
      details: null,
    );
  }

  @override
  Future<void> onEvent(KernelEvent event, PluginContext context) async {
    if (event.entry.pluginRef?.pluginId != id) return;
    switch (event) {
      case EntryCreated():
        break;
      case EntryCompleted(:final entry, :final day, :final value):
        await context.db.transaction((db) async {
          await _clear(db, entry.id, day);
          await _save(db, entry.id, day, value);
        });
      case EntryUncompleted(:final entry, :final day):
        await context.db.transaction((db) => _clear(db, entry.id, day));
    }
  }

  Future<void> _clear(PluginDb db, String entryId, Day day) async {
    for (final table in [setTable, cardioTable]) {
      await db.delete(
        table,
        where: 'entryId = ? AND day = ?',
        whereArgs: [entryId, day.iso],
      );
    }
  }

  Future<void> _save(
    PluginDb db,
    String entryId,
    Day day,
    Map<String, Object?> value,
  ) async {
    final exercises = trainingPlan[day.weekday]?.exercises ?? [];
    for (final e in exercises) {
      final kg = value[_kg(e)];
      final reps = value[_reps(e)];
      if (kg == null && reps == null) continue;
      await db.insert(setTable, {
        'entryId': entryId,
        'day': day.iso,
        'exercise': e.name,
        'kg': kg,
        'reps': reps,
      });
    }
    final minutes = value[_cardioMinutes];
    final intensity = value[_cardioIntensity];
    if (minutes == null && intensity == null) return;
    await db.insert(cardioTable, {
      'entryId': entryId,
      'day': day.iso,
      'minutes': minutes,
      'intensity': intensity,
    });
  }

  static String _kg(Exercise e) => '${e.name}.kg';
  static String _reps(Exercise e) => '${e.name}.reps';
}
