import 'dart:async';

import 'package:flutter/services.dart';

import '../../kernel/device/phone.dart';
import '../../kernel/voice/voice.dart';
import 'voice_notes.dart';

/// Schickt WhatsApp-Nachrichten vom Handy an den Laptop. Was nicht in seiner
/// `chats.md` steht, wirft der weg.
class ChatFeed {
  ChatFeed({
    required this._phone,
    required this._notes,
    required this._send,
    this._retries = const [
      Duration(seconds: 20),
      Duration(minutes: 2),
      Duration(minutes: 10),
    ],
  });

  final Phone _phone;
  final VoiceNotes _notes;
  final Future<Map<String, Object?>> Function(
    String path,
    Map<String, Object?> body,
  )
  _send;

  /// Die Tondatei kommt oft erst nach der Benachrichtigung.
  final List<Duration> _retries;

  Future<void>? _running;
  var _again = false;
  var _tries = 0;
  Timer? _retry;

  /// Läuft nie doppelt. Was dazwischen kommt, geht in der nächsten Runde mit.
  Future<void> sync() {
    _tries = 0;
    return _start();
  }

  Future<void> _start() {
    _retry?.cancel();
    _again = true;
    return _running ??= _loop().whenComplete(() => _running = null);
  }

  Future<void> _loop() async {
    while (_again) {
      _again = false;
      try {
        if (await _exchange() || _again) continue;
        if (_tries < _retries.length) {
          _retry = Timer(_retries[_tries++], _start);
        }
      } on VoiceException {
        // Laptop aus: Beim nächsten Kontakt geht alles noch einmal hin.
      } on PlatformException {
        // Android gibt die Nachrichten gerade nicht her.
      }
    }
  }

  /// `false`, wenn eine Sprachnachricht noch fehlt.
  Future<bool> _exchange() async {
    final rows = await _phone.invoke('recentMessages') as List?;
    final all = [
      for (final row in rows ?? const [])
        if (phoneMessageFromRow(row as Map) case final message
            when message.app == MessageApp.whatsApp)
          message,
    ];
    if (all.isEmpty) return true;
    final answer = await _send('push', {
      'messages': [for (final message in all) phoneMessageToRow(message)],
    });
    var complete = true;
    for (final row in answer['voices']! as List) {
      final message = phoneMessageFromRow(row as Map);
      final written = await _notes.writeOut([message], all);
      final text = spokenText(written.single.text);
      if (text == null) {
        complete = false;
      } else {
        await _send('voice', {'message': row, 'text': text});
      }
    }
    return complete;
  }

  /// Nur das Gesagte aus dem, was [VoiceNotes] vorlesen lässt. `null`, wenn es
  /// nicht geklappt hat.
  static String? spokenText(String text) {
    const sure = 'Sprachnachricht: ';
    const unsure = 'Sprachnachricht, Absender nicht sicher: ';
    if (text.startsWith(sure)) return text.substring(sure.length);
    if (text.startsWith(unsure)) {
      return '(Absender nicht sicher) ${text.substring(unsure.length)}';
    }
    return null;
  }
}
