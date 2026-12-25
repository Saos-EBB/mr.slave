import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:record/record.dart';

import 'voice.dart';

/// Mikrofon und Lautsprecher. Eigene Klasse, damit Tests ohne Gerät laufen.
class Audio {
  late final _recorder = AudioRecorder();
  late final _player = AudioPlayer();

  Future<void> startRecording() async {
    if (!await _recorder.hasPermission()) {
      throw const VoiceException('Mikrofon ist nicht erlaubt');
    }
    await _player.stop();
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 16000,
        numChannels: 1,
      ),
      path: '${Directory.systemTemp.path}/miniclaw-voice.wav',
    );
  }

  Future<Uint8List> stopRecording() async {
    final path = await _recorder.stop();
    if (path == null) throw const VoiceException('Aufnahme fehlgeschlagen');
    final file = File(path);
    final bytes = await file.readAsBytes();
    await file.delete();
    return bytes;
  }

  Future<void> cancelRecording() => _recorder.cancel();

  Future<void> stop() => _player.stop();

  Future<void> play(Uint8List wav) =>
      _player.play(BytesSource(wav, mimeType: 'audio/wav'));
}
