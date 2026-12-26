import 'package:material_ui/material_ui.dart';

import '../../kernel/laptop/job_board.dart';
import '../../kernel/ui/theme.dart';
import 'command_page.dart';
import 'commands.dart';

/// Alle festen Befehle, zum Starten ohne Sprache.
class CommandsPage extends StatefulWidget {
  const CommandsPage({required this.commands, required this.board, super.key});

  final LaptopCommands commands;
  final JobBoard board;

  @override
  State<CommandsPage> createState() => _CommandsPageState();
}

class _CommandsPageState extends State<CommandsPage> {
  @override
  void initState() {
    super.initState();
    widget.commands.refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Befehle')),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: widget.commands,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Was das Handy am Laptop starten darf, steht dort in '
              'commands.json.',
              style: TextStyle(color: AppColors.textSoft),
            ),
            const SizedBox(height: 16),
            if (widget.commands.error case final error?)
              Text(error, style: const TextStyle(color: AppColors.error)),
            for (final command in widget.commands.all)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton(
                  onPressed: () => Navigator.push<Object?>(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          CommandPage(command: command, board: widget.board),
                    ),
                  ),
                  child: Text(command.name),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
