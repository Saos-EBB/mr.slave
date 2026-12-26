import 'package:material_ui/material_ui.dart';

import '../../kernel/laptop/job_board.dart';
import '../../kernel/ui/theme.dart';
import '../../kernel/voice/voice.dart';
import 'commands.dart';

/// Das OK am Handy, dazu der letzte Lauf. Gibt beim Schließen nach "Starten"
/// die Meldung zurück.
class CommandPage extends StatefulWidget {
  const CommandPage({required this.command, required this.board, super.key});

  final LaptopCommand command;
  final JobBoard board;

  @override
  State<CommandPage> createState() => _CommandPageState();
}

class _CommandPageState extends State<CommandPage> {
  String? _error;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    widget.board.refresh();
  }

  Future<void> _send(Future<void> Function() action, {String? done}) async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await action();
      if (done != null && mounted) return Navigator.pop(context, done);
    } on VoiceException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final LaptopCommand(:name, :project, :run) = widget.command;
    const soft = TextStyle(color: AppColors.textSoft);
    return Scaffold(
      appBar: AppBar(title: Text(name)),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: widget.board,
          builder: (context, _) {
            final last = widget.board.jobs
                .where((job) => job.command == name)
                .firstOrNull;
            final open = last != null && last.state.isOpen;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text('Startet „$run“ am Laptop, direkt in $project.'),
                const SizedBox(height: 24),
                if (_error ?? widget.board.error case final error?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        error,
                        style: const TextStyle(color: AppColors.error),
                      ),
                    ),
                  ),
                OutlinedButton(
                  onPressed: _sending
                      ? null
                      : open
                      ? () => _send(() => widget.board.stop(last))
                      : () => _send(
                          () => widget.board.startCommand(name),
                          done: '$name läuft',
                        ),
                  child: Text(
                    _sending
                        ? 'Moment ...'
                        : open
                        ? 'Anhalten'
                        : 'Starten',
                  ),
                ),
                if (last != null) ...[
                  const Divider(height: 48),
                  Text('Zuletzt: ${last.state.label}', style: soft),
                  if (last.result.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SelectableText(last.result),
                  ],
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
