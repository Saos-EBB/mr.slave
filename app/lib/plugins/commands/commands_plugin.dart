import 'package:flutter/widgets.dart';

import '../../kernel/laptop/job_board.dart';
import '../../kernel/plugin/plugin.dart';
import 'command_page.dart';
import 'commands.dart';
import 'commands_page.dart';

/// Feste Befehle am Laptop, ohne Claude. Nichts läuft ohne "Starten".
class CommandsPlugin extends MiniclawPlugin {
  CommandsPlugin(this.commands, this.board);

  final LaptopCommands commands;
  final JobBoard board;

  @override
  String get id => 'commands';

  @override
  String get name => 'Befehle';

  @override
  Widget buildSettings() => CommandsPage(commands: commands, board: board);

  @override
  List<VoicePattern> get voicePatterns => [
    for (final command in commands.all)
      VoicePattern(
        command.spoken,
        (_, _) async => VoiceReply(
          '${command.name} prüfen und starten',
          page: CommandPage(command: command, board: board),
        ),
      ),
  ];
}
