import 'package:material_ui/material_ui.dart';

import '../../kernel/plugin/plugin.dart';
import '../../kernel/ui/theme.dart';

/// Der ganze Bericht zum Nachlesen, unten die Originale.
class ReportPage extends StatelessWidget {
  const ReportPage({required this.parts, super.key});

  final List<ReportPart> parts;

  @override
  Widget build(BuildContext context) {
    final details = [for (final part in parts) ?part.details];
    return Scaffold(
      appBar: AppBar(title: const Text('Bericht')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final part in parts) ...[
              Semantics(
                header: true,
                child: Text(
                  part.title,
                  style: const TextStyle(color: AppColors.accent),
                ),
              ),
              const SizedBox(height: 4),
              SelectableText(part.lines.join('\n')),
              const SizedBox(height: 24),
            ],
            if (details.isNotEmpty) ...[
              const Divider(height: 1),
              const SizedBox(height: 24),
              const Text(
                'Originale',
                style: TextStyle(color: AppColors.textSoft),
              ),
              const SizedBox(height: 4),
              SelectableText(details.join('\n')),
            ],
          ],
        ),
      ),
    );
  }
}
