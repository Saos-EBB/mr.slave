import 'dart:io';

import 'engines.dart';
import 'llm.dart';

/// Einstellungen aus `.env`, echte Umgebungsvariablen gehen vor.
class Config {
  Config(Map<String, String> env)
    : token = env['VOICE_TOKEN'] ?? '',
      port = int.parse(env['VOICE_PORT'] ?? '8095'),
      stt = _engine(
        env,
        'WHISPER_BIN',
        'WHISPER_MODEL',
        (bin, model) => whisper(binary: bin, model: model),
        testStt,
      ),
      tts = _engine(
        env,
        'PIPER_BIN',
        'PIPER_VOICE',
        (bin, voice) => piper(binary: bin, voice: voice),
        testTts,
      ),
      claude = env['CLAUDE_BIN'] ?? '',
      projects = env['CLAUDE_PROJECTS'] ?? '',
      llm = switch (env['LLM_URL'] ?? '') {
        '' => null,
        final url => localLlm(Uri.parse(url)),
      } {
    if (token.isEmpty) throw const FormatException('VOICE_TOKEN fehlt');
    if (claude.isEmpty) return;
    if (!File(claude).existsSync()) {
      throw FormatException('CLAUDE_BIN: Datei fehlt', claude);
    }
    if (!Directory(projects).existsSync()) {
      throw FormatException('CLAUDE_PROJECTS: Ordner fehlt', projects);
    }
  }

  factory Config.load(File file) => Config({
    if (file.existsSync()) ...parseEnv(file.readAsStringSync()),
    ...Platform.environment,
  });

  final String token;
  final int port;
  final Stt stt;
  final Tts tts;

  /// Programm von Claude Code, leer: Aufträge sind aus.
  final String claude;

  /// Ordner mit den Projekten für Aufträge.
  final String projects;

  /// `null`: Fragen sind aus.
  final Llm? llm;

  static T _engine<T>(
    Map<String, String> env,
    String binaryKey,
    String modelKey,
    T Function(String binary, String model) real,
    T test,
  ) {
    final binary = env[binaryKey] ?? '';
    final model = env[modelKey] ?? '';
    if (binary.isEmpty && model.isEmpty && env['VOICE_TEST'] == '1') {
      return test;
    }
    for (final (key, path) in [(binaryKey, binary), (modelKey, model)]) {
      if (!File(path).existsSync()) {
        throw FormatException('$key: Datei fehlt', path);
      }
    }
    return real(binary, model);
  }
}

/// `NAME=wert` pro Zeile, `#` leitet Kommentare ein.
Map<String, String> parseEnv(String text) => {
  for (final line in text.split('\n').map((l) => l.trim()))
    if (line.isNotEmpty && !line.startsWith('#') && line.contains('='))
      line.substring(0, line.indexOf('=')).trim(): line
          .substring(line.indexOf('=') + 1)
          .trim(),
};
