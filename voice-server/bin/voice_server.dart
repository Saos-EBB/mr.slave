import 'dart:io';

import 'package:voice_server/chats.dart';
import 'package:voice_server/commands.dart';
import 'package:voice_server/config.dart';
import 'package:voice_server/jobs.dart';
import 'package:voice_server/server.dart';

Future<void> main() async {
  final Config config;
  final List<LaptopCommand> commands;
  try {
    config = Config.load(File('.env'));
  } on FormatException catch (e) {
    stderr.writeln('.env: ${e.message} ${e.source ?? ''}');
    exitCode = 1;
    return;
  }
  try {
    commands = loadCommands(File('commands.json'));
  } on FormatException catch (e) {
    stderr.writeln('commands.json: ${e.message}');
    exitCode = 1;
    return;
  }
  final chats = await Chats.open(
    rules: File('chats.md'),
    folder: Directory('chats').absolute,
    notify: notifyDesktop,
    llm: config.llm,
  );
  chats.start();
  final server = await VoiceServer(
    token: config.token,
    stt: config.stt,
    tts: config.tts,
    llm: config.llm,
    chats: chats,
    jobs: config.claude.isEmpty
        ? null
        : await Jobs.open(
            claude: config.claude,
            root: Directory(config.projects),
            store: Directory('jobs').absolute,
            commands: commands,
          ),
  ).start(config.port);
  print('Voice-Server auf ${server.address.address}:${server.port}');
}
