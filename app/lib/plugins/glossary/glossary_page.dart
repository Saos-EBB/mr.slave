import 'package:material_ui/material_ui.dart';

import 'glossary.dart';

/// Alle Korrekturen, zum Ansehen und Löschen.
class GlossaryPage extends StatefulWidget {
  const GlossaryPage({required this.glossary, super.key});

  final Glossary glossary;

  @override
  State<GlossaryPage> createState() => _GlossaryPageState();
}

class _GlossaryPageState extends State<GlossaryPage> {
  Future<void> _remove(Correction correction) async {
    await widget.glossary.remove(correction);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final corrections = widget.glossary.corrections;
    return Scaffold(
      appBar: AppBar(title: const Text('Glossar')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Tippe nach dem Sprechen auf "Falsch verstanden", dann merkt '
              'sich miniclaw, was du gemeint hast.',
            ),
            const SizedBox(height: 16),
            for (final correction in corrections)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '„${correction.heard}“ heißt „${correction.meant}“'
                      '${correction.whole ? ' (ganzer Satz)' : ''}',
                    ),
                  ),
                  IconButton(
                    tooltip: '„${correction.heard}“ vergessen',
                    onPressed: () => _remove(correction),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
