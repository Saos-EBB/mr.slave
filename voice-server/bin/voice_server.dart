import 'dart:io';

import 'package:voice_server/server.dart';

Future<void> main() async {
  final token = Platform.environment['VOICE_TOKEN'] ?? '';
  if (token.isEmpty) {
    stderr.writeln('VOICE_TOKEN fehlt');
    exitCode = 1;
    return;
  }
  final port = int.parse(Platform.environment['VOICE_PORT'] ?? '8095');
  final server = await VoiceServer(token: token).start(port);
  print('Voice-Server auf ${server.address.address}:${server.port}');
}
