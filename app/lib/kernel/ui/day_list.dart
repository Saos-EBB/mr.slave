import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../actions.dart';
import '../day.dart';
import '../entry.dart';
import 'labels.dart';
import 'theme.dart';

/// Zeigt die Einträge der [days] untereinander und lädt nach jeder Änderung neu.
class DayList extends StatefulWidget {
  const DayList({
    required this.actions,
    required this.days,
    required this.today,
    required this.onToggle,
    required this.onOpen,
    this.header,
    super.key,
  });

  final EntryActions actions;
  final List<Day> days;
  final Day today;
  final void Function(Occurrence) onToggle;
  final void Function(Occurrence) onOpen;

  /// Scrollt mit den Einträgen mit.
  final Widget? header;

  @override
  State<DayList> createState() => _DayListState();
}

class _DayListState extends State<DayList> {
  List<(Day, List<Occurrence>)> _sections = const [];

  @override
  void initState() {
    super.initState();
    widget.actions.addListener(_load);
    _load();
  }

  @override
  void didUpdateWidget(DayList old) {
    super.didUpdateWidget(old);
    if (!listEquals(old.days, widget.days)) _load();
  }

  @override
  void dispose() {
    widget.actions.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final days = widget.days;
    final sections = [
      for (final day in days) (day, await widget.actions.occurrencesOn(day)),
    ];
    if (mounted && listEquals(days, widget.days)) {
      setState(() => _sections = sections);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    children: [
      ?widget.header,
      for (final (day, occurrences) in _sections) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
          child: Text(
            dayLabel(day),
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: day == widget.today ? AppColors.accent : AppColors.text,
            ),
          ),
        ),
        if (occurrences.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              'Nichts eingetragen',
              style: TextStyle(color: AppColors.textSoft),
            ),
          ),
        for (final o in occurrences)
          _OccurrenceTile(
            occurrence: o,
            onToggle: () => widget.onToggle(o),
            onOpen: () => widget.onOpen(o),
          ),
      ],
    ],
  );
}

class _OccurrenceTile extends StatelessWidget {
  const _OccurrenceTile({
    required this.occurrence,
    required this.onToggle,
    required this.onOpen,
  });

  final Occurrence occurrence;
  final VoidCallback onToggle;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final done = occurrence.done;
    final title = occurrence.entry.title;
    final details = occurrenceDetails(occurrence);
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        children: [
          Semantics(
            checked: done,
            label: '$title erledigt',
            child: InkWell(
              onTap: onToggle,
              child: SizedBox.square(
                dimension: 56,
                child: Center(
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: done ? AppColors.done : null,
                      border: Border.all(
                        width: 2,
                        color: done ? AppColors.done : AppColors.textSoft,
                      ),
                    ),
                    child: done
                        ? const Icon(Icons.check, size: 20, color: AppColors.bg)
                        : null,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: InkWell(
              onTap: onOpen,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 10, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      title,
                      style: TextStyle(color: done ? AppColors.textSoft : null),
                    ),
                    if (details.isNotEmpty)
                      Text(
                        details,
                        style: const TextStyle(
                          fontSize: 15,
                          color: AppColors.textSoft,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
