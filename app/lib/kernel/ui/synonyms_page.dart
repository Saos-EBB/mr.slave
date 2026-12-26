import 'package:material_ui/material_ui.dart';

import '../voice/synonyms.dart';

/// Alle Befehle mit ihren Synonymen, eigene Wörter kommen dazu.
class SynonymsPage extends StatefulWidget {
  const SynonymsPage({
    required this.actions,
    required this.synonyms,
    super.key,
  });

  final List<SpokenAction> actions;
  final Synonyms synonyms;

  @override
  State<SynonymsPage> createState() => _SynonymsPageState();
}

class _SynonymsPageState extends State<SynonymsPage> {
  late final _own = {
    for (final action in widget.actions)
      action.id: TextEditingController(text: widget.synonyms.own(action)),
  };

  @override
  void dispose() {
    for (final field in _own.values) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    await widget.synonyms.save({
      for (final MapEntry(:key, :value) in _own.entries)
        if (value.text.trim().isNotEmpty) key: value.text.trim(),
    });
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Befehle'),
      actions: [TextButton(onPressed: _save, child: const Text('Speichern'))],
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Bei "Eigene" kannst du Wörter dazuschreiben, mit Beistrich '
            'getrennt. Drei Punkte stehen für den Teil, der jedes Mal anders '
            'ist: "funk ... an".',
          ),
          for (final action in widget.actions) ...[
            const SizedBox(height: 32),
            Text(
              action.label,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text([action.command, ...action.synonyms].join(', ')),
            const SizedBox(height: 16),
            TextField(
              controller: _own[action.id],
              autocorrect: false,
              decoration: InputDecoration(labelText: 'Eigene: ${action.label}'),
            ),
          ],
        ],
      ),
    ),
  );
}
