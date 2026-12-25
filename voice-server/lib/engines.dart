import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

typedef Stt = Future<String> Function(Uint8List wav);
typedef Tts = Future<Uint8List> Function(String text);

Stt whisper({required String binary, required String model}) =>
    (wav) => _inTempDir((dir) async {
      final input = File('${dir.path}/in.wav');
      await input.writeAsBytes(wav);
      final out = await _run(binary, [
        ...['-m', model, '-l', 'de', '-nt', '-np', '-f', input.path],
      ]);
      return out.replaceAll(RegExp(r'\s+'), ' ').trim();
    });

Tts piper({required String binary, required String voice}) =>
    (text) => _inTempDir((dir) async {
      final output = File('${dir.path}/out.wav');
      // Piper liest pro Zeile einen Text.
      await _run(binary, [
        ...['--model', voice, '--output_file', output.path],
      ], input: text.replaceAll(RegExp(r'\s+'), ' '));
      return output.readAsBytes();
    });

/// Feste Antworten, solange Whisper oder Piper fehlen.
Future<String> testStt(Uint8List wav) async => 'morgen um 8 Müll rausbringen';

/// Eine halbe Sekunde Stille als WAV, 16 kHz mono.
Future<Uint8List> testTts(String text) async {
  const samples = 8000;
  final header = ByteData(44);
  void tag(int at, String s) {
    for (final (i, c) in s.codeUnits.indexed) {
      header.setUint8(at + i, c);
    }
  }

  tag(0, 'RIFF');
  header.setUint32(4, 36 + samples * 2, Endian.little);
  tag(8, 'WAVEfmt ');
  header
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, 1, Endian.little)
    ..setUint32(24, 16000, Endian.little)
    ..setUint32(28, 32000, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little);
  tag(36, 'data');
  header.setUint32(40, samples * 2, Endian.little);
  return Uint8List(44 + samples * 2)..setAll(0, header.buffer.asUint8List());
}

Future<T> _inTempDir<T>(Future<T> Function(Directory dir) action) async {
  final dir = await Directory.systemTemp.createTemp('miniclaw-voice-');
  try {
    return await action(dir);
  } finally {
    await dir.delete(recursive: true);
  }
}

Future<String> _run(String binary, List<String> args, {String? input}) async {
  final process = await Process.start(binary, args);
  final out = process.stdout.transform(utf8.decoder).join();
  final err = process.stderr
      .transform(const Utf8Decoder(allowMalformed: true))
      .join();
  if (input != null) process.stdin.writeln(input);
  await process.stdin.close();
  final code = await process.exitCode.timeout(
    const Duration(seconds: 60),
    onTimeout: () {
      process.kill(ProcessSignal.sigkill);
      throw ProcessException(binary, args, 'Nach 60 s abgebrochen');
    },
  );
  if (code != 0) throw ProcessException(binary, args, await err, code);
  return out;
}
