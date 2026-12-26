import 'package:material_ui/material_ui.dart';

import '../actions.dart';
import '../day.dart';
import '../entry.dart';
import 'labels.dart';
import 'theme.dart';

/// Der Monat von [selected] als Raster, Montag zuerst. Punkte zeigen, wie viel
/// an einem Tag eingetragen ist.
class MonthGrid extends StatefulWidget {
  const MonthGrid({
    required this.actions,
    required this.selected,
    required this.today,
    required this.onSelect,
    super.key,
  });

  final EntryActions actions;
  final Day selected;
  final Day today;
  final ValueChanged<Day> onSelect;

  @override
  State<MonthGrid> createState() => _MonthGridState();
}

class _MonthGridState extends State<MonthGrid> {
  Map<Day, List<Occurrence>> _occurrences = const {};

  @override
  void initState() {
    super.initState();
    widget.actions.addListener(_load);
    _load();
  }

  @override
  void didUpdateWidget(MonthGrid old) {
    super.didUpdateWidget(old);
    if (old.selected.firstOfMonth != widget.selected.firstOfMonth) _load();
  }

  @override
  void dispose() {
    widget.actions.removeListener(_load);
    super.dispose();
  }

  /// Volle Wochen, also auch Tage der Nachbarmonate.
  List<Day> get _days {
    final first = widget.selected.firstOfMonth;
    final last = first.addMonths(1).addDays(-1);
    return [
      for (
        var day = first.addDays(1 - first.weekday);
        !day.utc.isAfter(last.addDays(7 - last.weekday).utc);
        day = day.addDays(1)
      )
        day,
    ];
  }

  Future<void> _load() async {
    final month = widget.selected.firstOfMonth;
    final occurrences = {
      for (final day in _days) day: await widget.actions.occurrencesOn(day),
    };
    if (mounted && month == widget.selected.firstOfMonth) {
      setState(() => _occurrences = occurrences);
    }
  }

  @override
  Widget build(BuildContext context) {
    final days = _days;
    return Column(
      children: [
        Row(
          children: [
            for (final name in weekdayShort)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15,
                      color: AppColors.textSoft,
                    ),
                  ),
                ),
              ),
          ],
        ),
        for (var i = 0; i < days.length; i += 7)
          Row(
            children: [
              for (final day in days.skip(i).take(7))
                Expanded(child: _cell(day)),
            ],
          ),
      ],
    );
  }

  Widget _cell(Day day) {
    final occurrences = _occurrences[day] ?? const [];
    final selected = day == widget.selected;
    final inMonth = day.firstOfMonth == widget.selected.firstOfMonth;
    final isToday = day == widget.today;
    return Semantics(
      button: true,
      selected: selected,
      label: '${dayLabel(day)}, ${occurrences.length} eingetragen',
      excludeSemantics: true,
      onTap: () => widget.onSelect(day),
      child: InkWell(
        key: ValueKey(day.iso),
        onTap: () => widget.onSelect(day),
        child: Container(
          height: 52,
          decoration: BoxDecoration(
            color: inMonth ? AppColors.surface : AppColors.bg,
            border: Border.all(
              width: selected ? 2 : 0.5,
              color: selected ? AppColors.accent : AppColors.line,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 4,
            children: [
              Text(
                '${day.utc.day}',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontWeight: isToday ? FontWeight.bold : null,
                  color: isToday
                      ? AppColors.accent
                      : inMonth
                      ? AppColors.text
                      : AppColors.textSoft,
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 3,
                children: [
                  // Mehr als vier Punkte liest niemand ab.
                  for (final o in occurrences.take(4))
                    Container(
                      width: 6,
                      height: 6,
                      color: o.done ? AppColors.done : AppColors.accent,
                    ),
                  if (occurrences.isEmpty) const SizedBox(height: 6),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
