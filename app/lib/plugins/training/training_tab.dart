import 'package:material_ui/material_ui.dart';

import '../../kernel/day.dart';
import '../../kernel/plugin/plugin.dart';
import '../../kernel/ui/labels.dart';
import '../../kernel/ui/theme.dart';
import '../../kernel/ui/widgets.dart';
import 'plan.dart';
import 'training_plugin.dart';

typedef _Row = Map<String, Object?>;

/// Plan des gewählten Tages, unter jeder Übung die letzten Werte.
class TrainingTab extends StatefulWidget {
  const TrainingTab({required this.context, super.key});

  final PluginContext context;

  @override
  State<TrainingTab> createState() => _TrainingTabState();
}

class _TrainingTabState extends State<TrainingTab> {
  static const _shown = 3;
  static final planned = {
    for (final day in trainingPlan.values)
      for (final e in day.exercises) e.name,
  };

  late int _weekday = _nextTrainingDay(Day.today().weekday);
  Map<String, List<_Row>> _sets = const {};
  List<_Row> _cardio = const [];

  static int _nextTrainingDay(int today) => trainingPlan.keys.firstWhere(
    (d) => d >= today,
    orElse: () => trainingPlan.keys.first,
  );

  @override
  void initState() {
    super.initState();
    widget.context.changes.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.context.changes.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final db = widget.context.db;
    final sets = <String, List<_Row>>{};
    for (final day in trainingPlan.values) {
      for (final e in day.exercises) {
        sets[e.name] = await db.query(
          setTable,
          where: 'exercise = ?',
          whereArgs: [e.name],
          orderBy: 'day DESC, id DESC',
          limit: _shown,
        );
      }
    }
    // Per Sprache kommen auch Übungen, die in keinem Plan stehen.
    for (final row in await db.query(setTable, orderBy: 'day DESC, id DESC')) {
      final name = row['exercise']! as String;
      if (planned.contains(name)) continue;
      final rows = sets.putIfAbsent(name, () => []);
      if (rows.length < _shown) rows.add(row);
    }
    final cardio = await db.query(
      cardioTable,
      orderBy: 'day DESC, id DESC',
      limit: _shown,
    );
    if (!mounted) return;
    setState(() {
      _sets = sets;
      _cardio = cardio;
    });
  }

  @override
  Widget build(BuildContext context) {
    final plan = trainingPlan[_weekday]!;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final day in trainingPlan.keys)
              Choice(
                label: weekdayShort[day - 1],
                selected: day == _weekday,
                onTap: () => setState(() => _weekday = day),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text(plan.title, style: const TextStyle(fontWeight: FontWeight.bold)),
        for (final e in plan.exercises)
          _block('${e.name} · ${e.sets} x ${e.reps}', 'kg', 'Wdh', [
            for (final row in _sets[e.name] ?? const <_Row>[])
              (row['day'], row['kg'], row['reps']),
          ]),
        for (final name in _sets.keys.where((n) => !planned.contains(n)))
          _block('$name · nicht im Plan', 'kg', 'Wdh', [
            for (final row in _sets[name]!)
              (row['day'], row['kg'], row['reps']),
          ]),
        _block('Cardio', 'min', 'Int.', [
          for (final row in _cardio)
            (row['day'], row['minutes'], row['intensity']),
        ]),
      ],
    );
  }

  Widget _block(
    String title,
    String first,
    String second,
    List<(Object?, Object?, Object?)> rows,
  ) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title),
        const SizedBox(height: 4),
        if (rows.isEmpty)
          const Text('Noch keine Werte', style: _soft)
        else
          Table(
            border: TableBorder.all(color: AppColors.line),
            children: [
              _tableRow(['Tag', first, second], _soft),
              for (final (day, a, b) in rows)
                _tableRow([
                  shortDate(Day.parse(day! as String)),
                  _number(a),
                  _number(b),
                ], null),
            ],
          ),
      ],
    ),
  );

  static const _soft = TextStyle(fontSize: 15, color: AppColors.textSoft);

  static TableRow _tableRow(List<String> cells, TextStyle? style) => TableRow(
    children: [
      for (final cell in cells)
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(cell, style: style),
        ),
    ],
  );

  static String _number(Object? value) => switch (value) {
    null => '-',
    final double d when d == d.roundToDouble() => '${d.toInt()}',
    _ => '$value'.replaceAll('.', ','),
  };
}
