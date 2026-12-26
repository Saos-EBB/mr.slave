import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:timezone/timezone.dart' as tz;

import '../day.dart';
import 'audio.dart';
import 'laptop_voice.dart';
import 'parser.dart';
import 'voice.dart';
import 'voice_commands.dart';

enum VoiceState { offline, ready, recording, working }

/// Verbindung zum Voice-Server und Ablauf von der Aufnahme bis zum Befehl.
class VoiceController extends ChangeNotifier {
  VoiceController(this._commands, {Audio? audio}) : _audio = audio ?? Audio();

  static const _storage = FlutterSecureStorage();
  static const _urlKey = 'voice.url';
  static const _tokenKey = 'voice.token';
  static const _repliesKey = 'voice.replies';
  static const _maxRecording = Duration(seconds: 30);

  final VoiceCommands _commands;
  final Audio _audio;
  LaptopVoice? _voice;
  Timer? _limit;
  var _speechTurn = 0;

  /// Ob Antworten vorgelesen werden. Aus heißt: Sie stehen nur am Bildschirm.
  bool get speaksReplies => _speaksReplies;
  var _speaksReplies = true;

  static final _repliesCommand = RegExp(
    r'^(?:(?:mach|schalte?|stelle?) )?(?:die |deine )?(?:stimme|sprachausgabe) '
    r'(?:(an|ein)|aus|ab)$'
    r'|^(?:(?:sprich|rede?) (?:(wieder)|nicht(?: mehr)?)|sei (?:still|leise|ruhig))$',
    caseSensitive: false,
  );

  var _state = VoiceState.offline;
  VoiceState get state => _state;

  /// Warum das Mikro grau ist.
  String get hint => _hint;
  String _hint = 'Voice-Server in den Einstellungen eintragen';

  VoiceCommands get commands => _commands;

  /// Bekommt das Ergebnis jeder Aufnahme. [heard] schrieb Whisper, `null`,
  /// wenn es nicht so weit kam.
  void Function(VoiceOutcome outcome, String? heard)? onOutcome;

  String get url => _voice?.url.toString() ?? '';
  String get token => _voice?.token ?? '';

  /// Fertig, sobald Adresse und Token gelesen sind.
  Future<void>? _loading;

  Future<void> load() async {
    await (_loading = _readSettings());
    await check();
  }

  Future<void> _readSettings() async {
    _speaksReplies = await _storage.read(key: _repliesKey) != 'off';
    final url = await _storage.read(key: _urlKey);
    final token = await _storage.read(key: _tokenKey);
    if (url == null || token == null) return;
    _voice = LaptopVoice(url: Uri.parse(url), token: token);
  }

  Future<void> setSpeaksReplies(bool on) async {
    _speaksReplies = on;
    notifyListeners();
    if (!on) unawaited(stopSpeaking());
    await _storage.write(key: _repliesKey, value: on ? 'on' : 'off');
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

  /// Schreibt eine Tondatei für ein Modul auf, WAV oder Ogg Opus.
  Future<String> transcribe(Uint8List audio) async {
    await _loading;
    final voice = _voice;
    if (voice == null) {
      throw const VoiceException('Der Laptop ist nicht verbunden');
    }
    return voice.transcribe(audio);
  }

  /// Anfrage eines Moduls an den Laptop.
  Future<Map<String, Object?>> send(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    await _loading;
    final voice = _voice;
    if (voice == null) {
      throw const VoiceException('Voice-Server in den Einstellungen eintragen');
    }
    return voice.send(method, path, body);
  }

  Future<void> startRecording() async {
    if (_state != VoiceState.ready) return;
    _speechTurn++;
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
      final heard = cleanSpoken(text);
      await _run(_commands.correct(heard), heard: heard);
    } on VoiceException catch (e) {
      _fail(e.message);
      await check();
    }
  }

  /// Führt einen ausgebesserten Satz aus, als wäre er so gesprochen worden.
  Future<void> retry(String text) async {
    if (_busy) return;
    final before = _state;
    _set(VoiceState.working);
    try {
      await _run(text, heard: text, then: before);
    } on VoiceException catch (e) {
      _fail(e.message);
      await check();
    }
  }

  Future<void> _run(
    String text, {
    required String heard,
    VoiceState then = VoiceState.ready,
  }) async {
    final VoiceOutcome outcome;
    if (_repliesCommand.firstMatch(cleanSpoken(text)) case final m?) {
      final on = (m[1] ?? m[2]) != null;
      await setSpeaksReplies(on);
      outcome = VoiceDone(on ? 'Stimme ist an' : 'Stimme ist aus');
    } else {
      outcome = await _commands.run(
        text,
        tz.TZDateTime.now(vienna),
        ai: _voice,
      );
    }
    _set(then);
    onOutcome?.call(outcome, heard);
    switch (outcome) {
      case VoiceDone(:final message, :final aloud):
        if (_speaksReplies || aloud) await speak(message);
      case VoiceAnswer(:final answer):
        if (_speaksReplies) await speak(answer);
      case VoiceNotFound() || VoiceUnclear():
        break;
    }
  }

  /// Vorlesen ist Beiwerk: Klappt es nicht, steht der Text ja am Bildschirm.
  Future<void> speak(String text) async {
    final turn = ++_speechTurn;
    try {
      final wav = await _voice?.synthesize(text);
      if (wav != null && turn == _speechTurn) await _audio.play(wav);
    } on VoiceException {
      await check();
    }
  }

  /// Auch ein Text, der noch vom Laptop unterwegs ist, bleibt dann still.
  Future<void> stopSpeaking() {
    _speechTurn++;
    return _audio.stop();
  }

  bool get _busy =>
      _state == VoiceState.recording || _state == VoiceState.working;

  void _fail(String message) {
    _set(VoiceState.ready);
    onOutcome?.call(VoiceNotFound(message), null);
  }

  void _set(VoiceState state) {
    _state = state;
    notifyListeners();
  }
}
