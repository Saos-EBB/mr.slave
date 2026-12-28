import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:timezone/timezone.dart' as tz;

import '../day.dart';
import '../store.dart';
import 'audio.dart';
import 'laptop_voice.dart';
import 'parser.dart';
import 'voice.dart';
import 'voice_commands.dart';

enum VoiceState { offline, ready, recording, working }

/// Wann miniclaw spricht. Sonst steht alles nur am Bildschirm.
enum SpeakMode {
  always('on', 'An', 'Stimme ist an'),
  headphones(
    'headphones',
    'Nur mit Kopfhörer',
    'Stimme nur noch mit Kopfhörer',
  ),
  never('off', 'Aus', 'Stimme ist aus');

  const SpeakMode(this.key, this.label, this.confirmation);

  /// So steht es im Speicher.
  final String key;
  final String label;
  final String confirmation;
}

/// Verschlüsselter Speicher von Android, für Adresse und Token.
class SecureStore extends Store {
  const SecureStore();

  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
}

/// Verbindung zum Voice-Server und Ablauf von der Aufnahme bis zum Befehl.
class VoiceController extends ChangeNotifier {
  VoiceController(
    this._commands, {
    Audio? audio,
    this._store = const SecureStore(),
  }) : _audio = audio ?? Audio() {
    _audio.onUnplugged(stopSpeaking);
  }

  final Store _store;
  static const _urlKey = 'voice.url';
  static const _tokenKey = 'voice.token';
  static const _repliesKey = 'voice.replies';
  static const _maxRecording = Duration(seconds: 30);

  final VoiceCommands _commands;
  final Audio _audio;
  LaptopVoice? _voice;
  Timer? _limit;
  var _speechTurn = 0;

  SpeakMode get speakMode => _speakMode;
  var _speakMode = SpeakMode.always;

  /// [asked]: Vorlesen war ausdrücklich verlangt. Das geht auch bei "Aus", aber
  /// ohne Kopfhörer nie, wenn nur mit Kopfhörer eingestellt ist.
  Future<bool> maySpeak({required bool asked}) async => switch (_speakMode) {
    SpeakMode.always => true,
    SpeakMode.headphones => await _audio.hasHeadphones(),
    SpeakMode.never => asked,
  };

  static final _repliesCommand = RegExp(
    r'^(?:(?:mach|schalte?|stelle?) )?(?:die |deine )?(?:stimme|sprachausgabe) '
    r'(?:(an|ein)|aus|ab|((?:an )?(?:nur )?(?:mit|bei|über) kopfhörern?(?: an)?))$'
    r'|^(?:(?:sprich|rede?) (?:(wieder)|((?:nur )?(?:mit|bei|über) kopfhörern?)|nicht(?: mehr)?)|sei (?:still|leise|ruhig))$',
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
    final saved = await _store.read(_repliesKey);
    _speakMode = SpeakMode.values.firstWhere(
      (mode) => mode.key == saved,
      orElse: () => SpeakMode.always,
    );
    _voice = await savedLaptop(_store);
  }

  /// Die Verbindung aus den Einstellungen, `null`, solange nichts eingetragen
  /// ist.
  static Future<LaptopVoice?> savedLaptop(Store store) async {
    final url = await store.read(_urlKey);
    final token = await store.read(_tokenKey);
    return url == null || token == null
        ? null
        : LaptopVoice(url: Uri.parse(url), token: token);
  }

  Future<void> setSpeakMode(SpeakMode mode) async {
    _speakMode = mode;
    notifyListeners();
    if (!await maySpeak(asked: false)) unawaited(stopSpeaking());
    await _store.write(_repliesKey, mode.key);
  }

  /// Wirft [VoiceException] bei einer ungültigen Adresse.
  Future<void> configure(String url, String token) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) throw const VoiceException('Adresse ist ungültig');
    final voice = LaptopVoice(url: uri, token: token.trim());
    await _store.write(_urlKey, '$uri');
    await _store.write(_tokenKey, voice.token);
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
    VoiceOutcome outcome;
    if (_repliesCommand.firstMatch(cleanSpoken(text)) case final m?) {
      final mode = (m[2] ?? m[4]) != null
          ? SpeakMode.headphones
          : (m[1] ?? m[3]) != null
          ? SpeakMode.always
          : SpeakMode.never;
      await setSpeakMode(mode);
      outcome = VoiceDone(mode.confirmation);
    } else {
      outcome = await _commands.run(
        text,
        tz.TZDateTime.now(vienna),
        ai: _voice,
      );
    }
    final speaks = await maySpeak(asked: outcome is VoiceDone && outcome.aloud);
    // Was zum Vorlesen gedacht war, soll zum Lesen stehen bleiben.
    if (outcome
        case VoiceDone(
          :final message,
          aloud: true,
          undo: null,
          unclear: null,
          page: null,
        )
        when !speaks) {
      outcome = VoiceAnswer(heard, message);
    }
    _set(then);
    onOutcome?.call(outcome, heard);
    if (!speaks) return;
    switch (outcome) {
      case VoiceDone(:final message):
        await speak(message);
      case VoiceAnswer(:final answer):
        await speak(answer);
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
