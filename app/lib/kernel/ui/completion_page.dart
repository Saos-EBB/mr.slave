import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../plugin/plugin.dart';
import 'theme.dart';

/// Fragt beim Abhaken die Felder der Plugins ab. Gibt die Werte zurück, `null`
/// bei Abbruch. Leere Felder fehlen in den Werten.
class CompletionPage extends StatefulWidget {
  const CompletionPage({required this.title, required this.fields, super.key});

  final String title;
  final List<CompletionField> fields;

  @override
  State<CompletionPage> createState() => _CompletionPageState();
}

class _CompletionPageState extends State<CompletionPage> {
  late final _controllers = {
    for (final field in widget.fields) field.key: TextEditingController(),
  };
  Map<String, String> _errors = const {};

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final values = <String, Object?>{};
    final errors = <String, String>{};
    for (final field in widget.fields) {
      final text = _controllers[field.key]!.text.replaceAll(',', '.');
      if (text.isEmpty) continue;
      final number = field.decimal ? double.tryParse(text) : int.tryParse(text);
      if (number == null || number < field.min || number > field.max) {
        errors[field.key] = '${field.min} bis ${field.max}';
      } else {
        values[field.key] = number;
      }
    }
    if (errors.isNotEmpty) return setState(() => _errors = errors);
    Navigator.pop(context, values);
  }

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<CompletionField>>{};
    for (final field in widget.fields) {
      groups.putIfAbsent(field.group, () => []).add(field);
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          TextButton(onPressed: _save, child: const Text('Erledigt')),
          const SizedBox(width: 8),
        ],
      ),
      // Kein Lazy-Loading: "Weiter" auf der Tastatur braucht alle Felder.
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Alles optional.',
              style: TextStyle(color: AppColors.textSoft),
            ),
            for (final MapEntry(key: group, value: fields)
                in groups.entries) ...[
              Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 12),
                child: Text(group),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  for (final field in fields) Expanded(child: _input(field)),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _input(CompletionField field) => TextField(
    key: ValueKey(field.key),
    controller: _controllers[field.key],
    keyboardType: TextInputType.numberWithOptions(decimal: field.decimal),
    textInputAction: TextInputAction.next,
    inputFormatters: [
      FilteringTextInputFormatter.allow(
        RegExp(field.decimal ? '[0-9.,]' : '[0-9]'),
      ),
      LengthLimitingTextInputFormatter(6),
    ],
    decoration: InputDecoration(
      labelText: field.label,
      errorText: _errors[field.key],
    ),
  );
}
