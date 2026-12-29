import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../actions.dart' show EntryActions;
import '../voice/voice.dart';

/// Anfrage an den Voice-Server. Wirft [VoiceException].
typedef RemoteSend = Future<Map<String, Object?>> Function(
  String path,
  Map<String, Object?> body,
);

/// Der Desktop am einen Ende: schickt Befehle ans Handy und holt dessen Stand.
class DesktopLink extends ChangeNotifier {
  DesktopLink({
    required this._send,
    required this._outboxFile,
    required this._onState,
    this._retry = const Duration(seconds: 3),
  }) {
    if (_outboxFile.existsSync()) {
      _outbox.addAll(
        (jsonDecode(_outboxFile.readAsStringSync()) as List).cast(),
      );
    }
  }

  /// Danach gilt das Handy als nicht erreichbar.
  static const _ttl = Duration(seconds: 20);

  static const _maxFailures = 10;

  final RemoteSend _send;
  final Duration _retry;

  /// Änderungen, die das Handy noch nicht hat. Überleben einen Neustart.
  final File _outboxFile;
  final _outbox = <Map<String, Object?>>[];

  /// Übernimmt den Stand vom Handy.
  final Future<void> Function(Map<String, Object?> state) _onState;

  bool _closed = false;
  bool _sending = false;
  int? _revision;

  bool get isOnline => _online;
  var _online = false;

  int get pending => _outbox.length;

  /// Was zuletzt nicht geklappt hat.
  String? get error => _error;
  String? _error;

  void start() {
    unawaited(_pullLoop());
    unawaited(_flush());
  }

  /// Führt [local] gleich aus und merkt sich [op] fürs Handy.
  Future<T> mirror<T>(
    String op,
    Map<String, Object?> args,
    Future<T> Function() local,
  ) async {
    final command = {'id': EntryActions.newId(), 'op': op, 'args': args};
    // Zuerst merken, sonst überschreibt ein Stand vom Handy die Änderung.
    _outbox.add(command);
    final T result;
    try {
      result = await local();
    } catch (_) {
      _outbox.remove(command);
      rethrow;
    }
    _save();
    unawaited(_flush());
    return result;
  }

  /// Ein Befehl mit Antwort. Kommt er nicht an, passiert auch später nichts.
  /// [onStatus] meldet, wenn das Handy wartet oder sendet.
  Future<Object?> call(
    String op,
    Map<String, Object?> args, {
    void Function(String id, String status)? onStatus,
  }) async {
    final id = EntryActions.newId();
    var answer = await _send('send', {
      'id': id,
      'op': op,
      'args': args,
      'ttl': _ttl.inSeconds,
    });
    var failures = 0;
    while (true) {
      final status = answer['status']! as String;
      switch (status) {
        case 'done':
          return answer['result'];
        case 'cancelled':
          throw const VoiceException('Abgebrochen, nichts gesendet');
        case 'gone' || 'failed':
          throw VoiceException(
            answer['error'] as String? ??
                'Nicht sicher, ob es geklappt hat. Bitte am Handy nachsehen',
          );
      }
      onStatus?.call(id, status);
      try {
        answer = await _send('result', {'id': id, 'known': status});
        failures = 0;
      } on VoiceException {
        // Der Befehl kann am Handy trotzdem laufen, also nicht gleich aufgeben.
        if (_closed || ++failures > _maxFailures) {
          answer = const {'status': 'gone'};
          continue;
        }
        await Future<void>.delayed(_retry);
      }
    }
  }

  /// Wirkt nur, solange nichts unterwegs ist. Das Ergebnis kommt über [call].
  Future<void> cancel(String id) => _send('cancel', {'id': id});

  Future<void> _flush() async {
    if (_sending) return;
    _sending = true;
    try {
      while (_outbox.isNotEmpty && !_closed) {
        notifyListeners();
        final command = _outbox.first;
        try {
          var answer = await _send('send', command);
          while (!const {'done', 'failed', 'gone'}.contains(answer['status'])) {
            if (_closed) return;
            answer = await _send('result', {
              'id': command['id'],
              'known': answer['status'],
            });
          }
          // Der Server hat neu gestartet: gleicher Befehl, gleiche ID.
          if (answer['status'] == 'gone') continue;
          if (answer['status'] == 'failed') {
            _error = 'Am Handy nicht möglich: ${answer['error']}';
          }
          _outbox.remove(command);
          _save();
          if (_outbox.isEmpty) await _refresh();
        } on VoiceException {
          await Future<void>.delayed(_retry);
        }
      }
    } finally {
      _sending = false;
      if (!_closed) notifyListeners();
    }
  }

  Future<void> _refresh() async =>
      _apply(await _send('pull', {'revision': null}));

  Future<void> _pullLoop() async {
    while (!_closed) {
      try {
        await _apply(await _send('pull', {'revision': _revision}));
      } on VoiceException catch (e) {
        _set(online: false, error: e.message);
        await Future<void>.delayed(_retry);
      }
    }
  }

  Future<void> _apply(Map<String, Object?> answer) async {
    if (_closed) return;
    String? problem;
    if (answer case {
      'state': final Map<String, Object?> state,
      'revision': final int revision,
    }) {
      _revision = revision;
      // Eigene Änderungen fehlen darin noch. Danach holt _flush ihn neu.
      if (_outbox.isEmpty) {
        try {
          await _onState(state);
        } on FormatException catch (e) {
          problem = e.message;
        }
        _set(online: answer['online']! as bool, error: problem);
        return;
      }
    }
    _set(online: answer['online']! as bool, error: _error);
  }

  void _set({required bool online, required String? error}) {
    if (_closed || (online == _online && error == _error)) return;
    _online = online;
    _error = error;
    notifyListeners();
  }

  void _save() {
    _outboxFile.parent.createSync(recursive: true);
    File('${_outboxFile.path}.neu')
      ..writeAsStringSync(jsonEncode(_outbox), flush: true)
      ..renameSync(_outboxFile.path);
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}
