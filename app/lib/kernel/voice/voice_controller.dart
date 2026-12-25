import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:timezone/timezone.dart' as tz;

import '../day.dart';
import 'audio.dart';
import 'laptop_voice.dart';
import 'voice.dart';
import 'voice_commands.dart';

enum VoiceState { offline, ready, recording, working }

/// Verbindung zum Voice-Server und Ablauf von der Aufnahme bis zum Befehl.
class VoiceController extends ChangeNotifier {
  VoiceController(this._commands, {Audio? audio}) : _audio = audio ?? Audio();

  static const _storage = FlutterSecureStorage();
  static const _urlKey = 'voice.url';
  static const _tokenKey = 'voice.token';
  static const _maxRecording = Duration(seconds: 30);

  final VoiceCommands _commands;
  final Audio _audio;
  LaptopVoice? _voice;
  Timer? _limit;

  var _state = VoiceState.offline;
  VoiceState get state => _state;

  /// Warum das Mikro grau ist.
  String get hint => _hint;
  String _hint = 'Voice-Server in den Einstellungen eintragen';

  /// Bekommt das Ergebnis jeder Aufnahme.
  void Function(VoiceOutcome outcome)? onOutcome;

  String get url => _voice?.url.toString() ?? '';
  String get token => _voice?.token ?? '';

  /// Fertig, sobald Adresse und Token gelesen sind.
  Future<void>? _loading;

  Future<void> load() async {
    await (_loading = _readSettings());
    await check();
  }

  Future<void> _readSettings() async {
    final url = await _storage.read(key: _urlKey);
    final token = await _storage.read(key: _tokenKey);
    if (url == null || token == null) return;
    _voice = LaptopVoice(url: Uri.parse(url), token: token);
  }

  /// Wirft [VoiceException] bei einer ungültigen Adresse.
  Future<void> configure(String url, String token) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) throw const VoiceException('Adresse ist ungültig');
    final voice = LaptopVoice(url: uri, token: token.trim());
    await _storage.write(key: _urlKey, value: '$uri');
    await _storage.write(key: _tokenKey, value: voice.token);
    _voice?.close();
    _voice = voice;
    await check();
  }

  Future<void> check() async {
    await _loading;
    final voice = _voice;
    if (voice == null || _busy) return;
    try {
      await voice.check();
      if (!_busy) _set(VoiceState.ready);
    } on VoiceException catch (e) {
      _hint = e.message;
      if (!_busy) _set(VoiceState.offline);
    }
  }

  Future<void> startRecording() async {
    if (_state != VoiceState.ready) return;
    _set(VoiceState.working);
    try {
      await _audio.startRecording();
      _limit = Timer(_maxRecording, finishRecording);
      _set(VoiceState.recording);
    } on VoiceException catch (e) {
      _fail(e.message);
    } on PlatformException catch (e) {
      _fail('Aufnahme fehlgeschlagen: ${e.message}');
    }
  }

  Future<void> cancelRecording() async {
    if (_state != VoiceState.recording) return;
    _limit?.cancel();
    _set(VoiceState.working);
    await _audio.cancelRecording();
    _set(VoiceState.ready);
  }

  Future<void> finishRecording() async {
    if (_state != VoiceState.recording) return;
    _limit?.cancel();
    _set(VoiceState.working);
    try {
      final text = await _voice!.transcribe(await _audio.stopRecording());
      if (text.trim().isEmpty) return _fail('Nichts verstanden');
      final outcome = await _commands.run(text, tz.TZDateTime.now(vienna));
      _set(VoiceState.ready);
      onOutcome?.call(outcome);
      if (outcome is VoiceDone) await speak(outcome.message);
    } on VoiceException catch (e) {
      _fail(e.message);
      await check();
    }
  }

  /// Vorlesen ist Beiwerk: Klappt es nicht, steht der Text ja am Bildschirm.
  Future<void> speak(String text) async {
    try {
      final wav = await _voice?.synthesize(text);
      if (wav != null) await _audio.play(wav);
    } on VoiceException {
      await check();
    }
  }

  bool get _busy =>
      _state == VoiceState.recording || _state == VoiceState.working;

  void _fail(String message) {
    _set(VoiceState.ready);
    onOutcome?.call(VoiceNotFound(message));
  }

  void _set(VoiceState state) {
    _state = state;
    notifyListeners();
  }
}
