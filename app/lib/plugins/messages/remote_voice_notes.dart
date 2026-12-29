import 'dart:typed_data';

import '../../kernel/device/phone.dart';
import '../../kernel/remote/desktop_link.dart';
import '../../kernel/voice/voice.dart';
import 'voice_notes.dart';

/// Die Tondateien liegen am Handy, also schreibt sie auch das Handy auf.
class RemoteVoiceNotes extends VoiceNotes {
  RemoteVoiceNotes(this._link)
    : super(phone: const Phone(), transcribe: _never);

  static const op = 'voiceNotes';

  final DesktopLink _link;

  static Future<String> _never(Uint8List audio) => throw UnimplementedError();

  @override
  Future<List<PhoneMessage>> writeOut(
    List<PhoneMessage> messages,
    List<PhoneMessage> all,
  ) async {
    if (!messages.any(VoiceNotes.isVoice)) return messages;
    try {
      final rows = await _link.call(op, {
        'messages': [for (final m in messages) phoneMessageToRow(m)],
        'all': [for (final m in all) phoneMessageToRow(m)],
      });
      return _read(rows);
    } on VoiceException {
      // Dann steht dort weiter "Sprachnachricht (0:12)".
      return messages;
    }
  }

  static List<PhoneMessage> _read(Object? rows) => [
    for (final row in rows! as List) phoneMessageFromRow(row as Map),
  ];

  /// Die Seite am Handy.
  static Future<Object?> answer(
    VoiceNotes notes,
    Map<String, Object?> args,
  ) async => [
    for (final m in await notes.writeOut(
      _read(args['messages']),
      _read(args['all']),
    ))
      phoneMessageToRow(m),
  ];
}
