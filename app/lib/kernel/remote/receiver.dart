import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import '../store.dart';
import '../voice/voice.dart';
import 'desktop_link.dart' show RemoteSend;

/// Meldet dem Desktop, wie weit es ist. `false`: Er hat abgebrochen.
typedef Progress = Future<bool> Function(String status);

typedef RemoteOp = Future<Object?> Function(
  String op,
  Map<String, Object?> args,
  Progress progress,
);

/// Der Desktop hat abgebrochen, bevor etwas passiert ist.
class Cancelled implements Exception {
  const Cancelled();
}

/// Das Handy am anderen Ende: holt Befehle ab, führt sie aus und schickt den
/// eigenen Stand.
class Receiver {
  Receiver({
    required this._send,
    required this._change,
    required this._act,
    required this._snapshot,
    required this._store,
    this._onContact,
    this._pause = const Duration(seconds: 10),
  });

  static const _seenKey = 'remote.seen';
  static const _maxSeen = 300;
  static const _longestPause = Duration(minutes: 1);

  final RemoteSend _send;

  /// Änderungen an den Daten, streng der Reihe nach.
  final Future<void> Function(String op, Map<String, Object?> args) _change;

  /// Alles andere. Darf dauern und hält nichts auf.
  final RemoteOp _act;
  final Future<Map<String, Object?>> Function() _snapshot;
  final Store _store;
  final Duration _pause;

  /// Der Laptop ist da, beim ersten Mal und nach jeder Pause.
  final void Function()? _onContact;

  final _active = <String>{};
  final _seen = <String>[];
  Future<void> _queue = Future.value();
  String? _pushed;
  Future<void>? _pushing;
  var _pushAgain = false;
  var _closed = false;

  void close() => _closed = true;

  Future<void> run() async {
    if (await _store.read(_seenKey) case final saved?) {
      _seen.addAll((jsonDecode(saved) as List).cast());
    }
    var pause = _pause;
    var isAway = true;
    while (!_closed) {
      try {
        final answer = await _send('next', {
          'active': [..._active],
        });
        pause = _pause;
        if (isAway) _onContact?.call();
        isAway = false;
        if (answer['command'] case final Map<String, Object?> command) {
          await _take(command);
        }
        if (answer['hasState'] == false) {
          _pushed = null;
          await push();
        }
      } on VoiceException {
        isAway = true;
        // Laptop aus: seltener fragen, das spart Akku.
        await Future<void>.delayed(pause);
        pause *= 2;
        if (pause > _longestPause) pause = _longestPause;
      }
    }
  }

  /// Schickt den Stand, wenn er sich geändert hat. Läuft nie doppelt.
  Future<void> push() {
    _pushAgain = true;
    return _pushing ??= _pushLoop().whenComplete(() => _pushing = null);
  }

  Future<void> _pushLoop() async {
    while (_pushAgain) {
      _pushAgain = false;
      final state = await _snapshot();
      final json = jsonEncode(state);
      if (json == _pushed) continue;
      try {
        await _send('push', {'state': state});
        _pushed = json;
      } on VoiceException {
        // Der nächste Kontakt zeigt, dass der Stand fehlt.
        _pushed = null;
      }
    }
  }

  Future<void> _take(Map<String, Object?> command) async {
    final id = command['id']! as String;
    final op = command['op']! as String;
    final args = (command['args'] as Map? ?? const {}).cast<String, Object?>();
    final isChange = op.startsWith('data.');
    if (_active.contains(id)) return;
    _active.add(id);
    if (_seen.contains(id)) {
      // Schon einmal bekommen, nur die Antwort ging verloren.
      await _finish(
        id,
        isChange ? 'done' : 'failed',
        error: isChange
            ? null
            : 'Nicht sicher, ob es geklappt hat. Bitte am Handy nachsehen',
      );
      return;
    }
    _seen.add(id);
    if (_seen.length > _maxSeen) _seen.removeAt(0);
    // Vor dem Ausführen merken: lieber einmal zu wenig als doppelt gesendet.
    await _store.write(_seenKey, jsonEncode(_seen));
    if (isChange) {
      _queue = _queue.then(
        (_) => _execute(id, () async {
          await _change(op.substring('data.'.length), args);
          // Der Desktop holt den Stand, sobald er "done" sieht.
          await push();
          return null;
        }),
      );
    } else {
      unawaited(
        _execute(id, () => _act(op, args, (status) => _report(id, status))),
      );
    }
  }

  Future<void> _execute(String id, Future<Object?> Function() run) async {
    try {
      await _finish(id, 'done', result: await run());
    } on Cancelled {
      _active.remove(id);
    } on PlatformException catch (e) {
      await _finish(id, 'failed', error: e.message ?? 'Hat nicht geklappt');
    } on VoiceException catch (e) {
      await _finish(id, 'failed', error: e.message);
    } on StateError catch (e) {
      await _finish(id, 'failed', error: e.message);
    } catch (e) {
      await _finish(id, 'failed', error: '$e');
    }
  }

  Future<bool> _report(String id, String status) async =>
      (await _send('update', {'id': id, 'status': status}))['ok']! as bool;

  Future<void> _finish(
    String id,
    String status, {
    Object? result,
    String? error,
  }) async {
    for (var tries = 0; tries < 5; tries++) {
      try {
        await _send('update', {
          'id': id,
          'status': status,
          'result': result,
          'error': error,
        });
        break;
      } on VoiceException {
        await Future<void>.delayed(_pause);
      }
    }
    _active.remove(id);
  }
}
