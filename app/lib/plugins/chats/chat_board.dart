import 'package:flutter/foundation.dart';

import '../../kernel/voice/voice.dart';

typedef ChatLine = ({
  String sender,
  String text,
  DateTime time,
  bool isVoice,

  /// Das Gesagte einer Sprachnachricht, wenn es schon aufgeschrieben ist.
  String? spoken,

  /// Zusammenfassung davon, nur bei langen.
  String? short,
});

typedef Chat = ({
  String title,

  /// Name in WhatsApp.
  String name,
  bool isGroup,
  String? summary,
  bool isBusy,
  List<ChatLine> lines,
});

/// Die Chats aus `chats.md`, wie sie am Laptop liegen.
class ChatBoard extends ChangeNotifier {
  ChatBoard(this._pull, {this._pause = const Duration(seconds: 5)});

  /// Antwortet, sobald es neuer als der bekannte Stand ist.
  final Future<Map<String, Object?>> Function(int? known) _pull;
  final Duration _pause;
  int? _revision;
  var _closed = false;

  /// `null`, bis die erste Antwort da ist.
  List<Chat>? get chats => _chats;
  List<Chat>? _chats;

  /// Zeilen aus `chats.md`, die nicht verstanden wurden.
  List<String> get problems => _problems;
  List<String> _problems = const [];

  String? get error => _error;
  String? _error;

  Future<void> run() async {
    while (!_closed) {
      try {
        _take(await _pull(_revision));
      } on VoiceException catch (e) {
        if (_closed) return;
        _error = e.message;
        notifyListeners();
        await Future<void>.delayed(_pause);
      }
    }
  }

  void _take(Map<String, Object?> answer) {
    if (_closed) return;
    final hadError = _error != null;
    _error = null;
    _revision = answer['revision'] as int?;
    if (answer['chats'] case final List<Object?> rows) {
      _problems = (answer['problems']! as List).cast();
      _chats = [for (final row in rows) _chat(row! as Map<String, Object?>)];
    } else if (!hadError) {
      return;
    }
    notifyListeners();
  }

  static Chat _chat(Map<String, Object?> row) => (
    title: row['title']! as String,
    name: row['chat']! as String,
    isGroup: row['group']! as bool,
    summary: row['summary'] as String?,
    isBusy: row['busy']! as bool,
    lines: [
      for (final line
          in (row['messages']! as List).cast<Map<String, Object?>>())
        (
          sender: line['sender']! as String,
          text: line['text']! as String,
          time: DateTime.fromMillisecondsSinceEpoch(line['time']! as int),
          isVoice: line['voice']! as bool,
          spoken: line['spoken'] as String?,
          short: line['short'] as String?,
        ),
    ],
  );

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}
