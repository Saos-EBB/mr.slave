import 'dart:io';

import 'package:voice_server/config.dart';
import 'package:voice_server/jobs.dart';
import 'package:voice_server/server.dart';

Future<void> main() async {
  final Config config;
  try {
    config = Config.load(File('.env'));
  } on FormatException catch (e) {
    stderr.writeln('.env: ${e.message} ${e.source ?? ''}');
    exitCode = 1;
    return;
  }
  final server = await VoiceServer(
    token: config.token,
    stt: config.stt,
    tts: config.tts,
    llm: config.llm,
    jobs: config.claude.isEmpty
        ? null
        : await Jobs.open(
            claude: config.claude,
            root: Directory(config.projects),
            store: Directory('jobs').absolute,
          ),
  ).start(config.port);
  print('Voice-Server auf ${server.address.address}:${server.port}');
}
