import 'dart:async';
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

/// WhatsApp speichert Sprachnachrichten als Ogg Opus, Whisper will WAV.
Future<Uint8List> oggToWav(Uint8List ogg) => _inTempDir((dir) async {
  final input = File('${dir.path}/in.ogg');
  final output = File('${dir.path}/out.wav');
  await input.writeAsBytes(ogg);
  await _run('ffmpeg', [
    ...['-nostdin', '-v', 'error', '-protocol_whitelist', 'file'],
    ...['-f', 'ogg', '-i', input.path],
    ...['-t', '900', '-ac', '1', '-ar', '16000', output.path],
  ]);
  return output.readAsBytes();
});

/// Piper bleibt laufen: Das Laden der Stimme dauert länger als das Sprechen.
Tts piper({required String binary, required String voice}) {
  Future<_Piper>? running;
  Future<void> queue = Future.value();

  Future<Uint8List> speak(String text) async {
    final piper = await (running ??= _Piper.start(binary, voice));
    try {
      return await piper.speak(text);
    } catch (_) {
      // Der nächste Text bekommt einen frischen Prozess.
      piper.close();
      running = null;
      rethrow;
    }
  }

  return (text) {
    // Ein Text nach dem anderen, sonst sind die Antworten nicht zuzuordnen.
    final result = queue.then((_) => speak(text));
    queue = result.then((_) {}, onError: (_) {});
    return result;
  };
}

class _Piper {
  _Piper(this._binary, this._process, this._dir) {
    _process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen(_onLog, onDone: _onExit);
    _process.stdout.drain<void>();
    // Ein beendeter Prozess meldet sich über [_onExit].
    _process.stdin.done.ignore();
  }

  static Future<_Piper> start(String binary, String voice) async {
    final dir = await Directory.systemTemp.createTemp('miniclaw-piper-');
    try {
      final process = await Process.start(binary, [
        ...['--model', voice, '--output_dir', dir.path],
      ]);
      return _Piper(binary, process, dir);
    } catch (_) {
      await dir.delete(recursive: true);
      rethrow;
    }
  }

  final String _binary;
  final Process _process;
  final Directory _dir;
  Completer<String>? _written;
  var _lastLog = '';
  var _exited = false;

  Future<Uint8List> speak(String text) async {
    if (_exited) throw _failed();
    final written = _written = Completer();
    // Piper liest pro Zeile einen Text und nennt danach die fertige Datei.
    _process.stdin.writeln(text.replaceAll(RegExp(r'\s+'), ' '));
    await _process.stdin.flush();
    final file = File(
      await written.future.timeout(const Duration(seconds: 60)),
    );
    final wav = await file.readAsBytes();
    await file.delete();
    return wav;
  }

  void close() => _process.kill(ProcessSignal.sigkill);

  void _onLog(String line) {
    _lastLog = line;
    final path = RegExp(r'Wrote (.+\.wav)$').firstMatch(line)?[1];
    if (path != null && _written?.isCompleted == false) {
      _written!.complete(path);
    }
  }

  void _onExit() {
    _exited = true;
    if (_written?.isCompleted == false) _written!.completeError(_failed());
    _dir.delete(recursive: true).ignore();
  }

  ProcessException _failed() =>
      ProcessException(_binary, const [], 'Piper ist beendet: $_lastLog');
}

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

Future<String> _run(String binary, List<String> args) async {
  final process = await Process.start(binary, args);
  final out = process.stdout.transform(utf8.decoder).join();
  final err = process.stderr
      .transform(const Utf8Decoder(allowMalformed: true))
      .join();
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
