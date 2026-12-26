import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../actions.dart';
import '../day.dart';
import '../entry.dart';
import 'labels.dart';
import 'theme.dart';
import 'widgets.dart';

/// Legt einen Eintrag an oder ändert den aus [occurrence]. Gibt beim Schließen
/// den Text für die Rückgängig-Leiste zurück.
class EditPage extends StatefulWidget {
  const EditPage({
    required this.actions,
    required this.day,
    this.occurrence,
    this.title,
    this.onMisheard,
    super.key,
  });

  final EntryActions actions;

  /// Vorgabe für das Datum.
  final Day day;
  final Occurrence? occurrence;

  /// Vorgabe für den Titel, z. B. nicht verstandene Sprache.
  final String? title;

  /// Der Titel kommt aus der Sprache und stimmt vielleicht nicht.
  final VoidCallback? onMisheard;

  @override
  State<EditPage> createState() => _EditPageState();
}

class _EditPageState extends State<EditPage> {
  static const _source = 'tipp';

  late final Entry? _old = widget.occurrence?.entry;
  late final _title = TextEditingController(text: _old?.title ?? widget.title);
  late final _tag = TextEditingController(text: _old?.tag);
  late final _note = TextEditingController(text: _old?.note);
  late final _duration = TextEditingController(
    text: _old?.durationMin?.toString(),
  );
  late final _remind = TextEditingController(text: _old?.remindMin?.toString());

  late EntryKind _kind = _old?.kind ?? EntryKind.task;
  late bool _series = _old?.isSeries ?? false;
  late Day _date = _old?.date ?? widget.day;
  late final Set<int> _weekdays = {...?_old?.weekdays};
  late String? _time = _old?.time;
  late Slot? _slot = _old?.slot;
  String? _error;

  @override
  void dispose() {
    for (final c in [_title, _tag, _note, _duration, _remind]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      return setState(() => _error = 'Titel fehlt');
    }
    if (_series && _weekdays.isEmpty) {
      return setState(() => _error = 'Mindestens einen Wochentag wählen');
    }
    final entry = Entry(
      id: _old?.id ?? '',
      title: _title.text,
      tag: _tag.text.trim(),
      kind: _kind,
      date: _series ? null : _date,
      weekdays: _series ? _weekdays : const {},
      time: _time,
      slot: _slot,
      durationMin: int.tryParse(_duration.text),
      remindMin: _time == null ? null : int.tryParse(_remind.text),
      pluginRef: _old?.pluginRef,
      note: _note.text.trim(),
    );
    if (_old == null) {
      await widget.actions.createEntry(entry, source: _source);
      return _close('Eingetragen: ${entry.title.trim()}');
    }
    if (_old.isSeries &&
        !await confirm(
          context,
          question: 'Das ändert alle Tage der Serie „${_old.title}“.',
          action: 'Serie ändern',
        )) {
      return;
    }
    await widget.actions.updateEntry(entry, source: _source);
    _close('Geändert: ${entry.title.trim()}');
  }

  Future<void> _delete(Entry entry) async {
    final ok = await confirm(
      context,
      question: entry.isSeries
          ? 'Die ganze Serie „${entry.title}“ löschen?'
          : '„${entry.title}“ löschen?',
      action: 'Löschen',
    );
    if (!ok) return;
    await widget.actions.deleteEntry(entry.id, source: _source);
    _close('Gelöscht: ${entry.title}');
  }

  Future<void> _skip(Occurrence o) async {
    await widget.actions.skipOccurrence(o.entry.id, o.day, source: _source);
    _close('Fällt aus: ${o.entry.title}');
  }

  Future<void> _move(Occurrence o) async {
    final to = await _pickDay(o.shownOn);
    if (to == null) return;
    await widget.actions.moveOccurrence(o.entry.id, o.day, to, source: _source);
    _close('Verschoben: ${o.entry.title}, ${dayLabel(to)}');
  }

  void _close(String message) {
    if (mounted) Navigator.pop(context, message);
  }

  Future<Day?> _pickDay(Day initial) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.utc,
      firstDate: DateTime.utc(2020),
      lastDate: DateTime.utc(2100),
    );
    return picked == null ? null : Day.fromDate(picked);
  }

  Future<void> _pickTime() async {
    final [hour, minute] = (_time ?? '12:00')
        .split(':')
        .map(int.parse)
        .toList();
    final picked = await showTimePicker(
      context: context,
      initialEntryMode: TimePickerEntryMode.input,
      // Sonst muss man die vorbelegten Ziffern erst löschen.
      emptyInitialInput: true,
      initialTime: TimeOfDay(hour: hour, minute: minute),
    );
    if (picked == null) return;
    String two(int n) => '$n'.padLeft(2, '0');
    setState(() {
      _time = '${two(picked.hour)}:${two(picked.minute)}';
      _slot = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final occurrence = widget.occurrence;
    return Scaffold(
      appBar: AppBar(
        title: Text(_old == null ? 'Neuer Eintrag' : 'Bearbeiten'),
        actions: [
          TextButton(onPressed: _save, child: const Text('Speichern')),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_error case final error?)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                error,
                style: const TextStyle(color: AppColors.error),
              ),
            ),
          if (occurrence != null && occurrence.entry.isSeries) ...[
            _heading('Nur ${dayLabel(occurrence.shownOn)}'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => _skip(occurrence),
                  child: const Text('Auslassen'),
                ),
                OutlinedButton(
                  onPressed: () => _move(occurrence),
                  child: const Text('Verschieben'),
                ),
              ],
            ),
            _heading('Ganze Serie'),
          ],
          if (widget.onMisheard case final onMisheard?)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: OutlinedButton(
                onPressed: onMisheard,
                child: const Text('Falsch verstanden'),
              ),
            ),
          _field(_title, 'Titel', autofocus: _old == null),
          _field(_tag, 'Bereich'),
          _choices([
            for (final (kind, label) in [
              (EntryKind.task, 'Aufgabe'),
              (EntryKind.termin, 'Termin'),
            ])
              Choice(
                label: label,
                selected: _kind == kind,
                onTap: () => setState(() => _kind = kind),
              ),
          ]),
          _heading('Tag'),
          _choices([
            for (final (series, label) in [
              (false, 'Einmalig'),
              (true, 'Serie'),
            ])
              Choice(
                label: label,
                selected: _series == series,
                onTap: () => setState(() => _series = series),
              ),
          ]),
          if (_series)
            _choices([
              for (final (i, label) in weekdayShort.indexed)
                Choice(
                  label: label,
                  selected: _weekdays.contains(i + 1),
                  onTap: () => setState(() {
                    if (!_weekdays.remove(i + 1)) _weekdays.add(i + 1);
                  }),
                ),
            ], spacing: 6)
          else
            _choices([
              OutlinedButton(
                onPressed: () async {
                  final day = await _pickDay(_date);
                  if (day != null) setState(() => _date = day);
                },
                child: Text('${dayLabel(_date)}${_date.utc.year}'),
              ),
            ]),
          _heading('Zeit'),
          _choices([
            Choice(
              label: _time ?? 'Uhrzeit',
              selected: _time != null,
              onTap: _pickTime,
            ),
            for (final slot in Slot.values)
              Choice(
                label: slotLabel(slot),
                selected: _slot == slot,
                onTap: () => setState(() {
                  _slot = slot;
                  _time = null;
                }),
              ),
            Choice(
              label: 'Egal',
              selected: _time == null && _slot == null,
              onTap: () => setState(() {
                _slot = null;
                _time = null;
              }),
            ),
          ]),
          _field(_duration, 'Dauer in Minuten', number: true),
          if (_time != null)
            _field(_remind, 'Erinnerung, Minuten vorher', number: true),
          _field(_note, 'Notiz', maxLines: 4),
          if (_old case final old?)
            OutlinedButton(
              onPressed: () => _delete(old),
              style: OutlinedButton.styleFrom(foregroundColor: AppColors.error),
              child: Text(old.isSeries ? 'Serie löschen' : 'Löschen'),
            ),
        ],
      ),
    );
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 8),
    child: Text(text, style: const TextStyle(color: AppColors.textSoft)),
  );

  Widget _choices(List<Widget> children, {double spacing = 8}) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Wrap(spacing: spacing, runSpacing: 8, children: children),
  );

  Widget _field(
    TextEditingController controller,
    String label, {
    bool number = false,
    bool autofocus = false,
    int maxLines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextField(
      controller: controller,
      autofocus: autofocus,
      minLines: 1,
      maxLines: maxLines,
      keyboardType: number ? TextInputType.number : null,
      inputFormatters: [
        if (number) ...[
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(4),
        ],
      ],
      decoration: InputDecoration(labelText: label),
    ),
  );
}
