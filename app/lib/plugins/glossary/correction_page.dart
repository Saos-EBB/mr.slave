import 'package:material_ui/material_ui.dart';

import '../../kernel/ui/theme.dart';
import '../../kernel/ui/widgets.dart';
import 'glossary.dart';

/// "Falsch verstanden": gibt beim Schließen den gemeinten Satz zurück.
class CorrectionPage extends StatefulWidget {
  const CorrectionPage({
    required this.glossary,
    required this.heard,
    super.key,
  });

  final Glossary glossary;
  final String heard;

  @override
  State<CorrectionPage> createState() => _CorrectionPageState();
}

class _CorrectionPageState extends State<CorrectionPage> {
  late final _meant = TextEditingController(
    text: widget.glossary.correct(widget.heard),
  );
  String? _error;

  /// `null`, bis Kevin selbst wählt.
  bool? _whole;

  @override
  void dispose() {
    _meant.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final meant = _meant.text.trim();
    if (meant.isEmpty || meant == widget.heard) {
      return setState(() => _error = 'Schreib, was du gemeint hast');
    }
    final part = difference(widget.heard, meant);
    final whole = part == null || _isWhole(part.heard);
    await widget.glossary.add((
      heard: whole ? widget.heard : part.heard,
      meant: whole ? meant : part.meant,
      whole: whole,
    ));
    if (mounted) Navigator.pop(context, meant);
  }

  bool _isWhole(String heard) => _whole ?? isCommon(heard);

  @override
  Widget build(BuildContext context) {
    final part = difference(widget.heard, _meant.text);
    return Scaffold(
      appBar: AppBar(title: const Text('Falsch verstanden')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('Gehört', style: TextStyle(color: AppColors.textSoft)),
            const SizedBox(height: 8),
            Text(widget.heard),
            const SizedBox(height: 24),
            TextField(
              controller: _meant,
              autofocus: true,
              minLines: 1,
              maxLines: 4,
              onChanged: (_) => setState(() => _error = null),
              decoration: InputDecoration(
                labelText: 'Gemeint',
                errorText: _error,
              ),
            ),
            if (part != null) ...[
              const SizedBox(height: 24),
              const Text('Merken'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (whole, label) in [
                    (false, 'Immer: „${part.heard}“ heißt „${part.meant}“'),
                    (true, 'Nur für diesen Satz'),
                  ])
                    Choice(
                      label: label,
                      selected: _isWhole(part.heard) == whole,
                      onTap: () => setState(() => _whole = whole),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 24),
            OutlinedButton(
              onPressed: _save,
              child: const Text('Merken und ausführen'),
            ),
          ],
        ),
      ),
    );
  }
}
