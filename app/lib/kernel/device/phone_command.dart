import 'package:flutter/services.dart';

import '../plugin/plugin.dart';

/// Sprachbefehl, der etwas am Handy auslöst. Fehler von Android werden zur
/// Meldung. [run] gibt `null` zurück, wenn es doch nicht gemeint war.
VoicePattern phoneCommand(
  String pattern,
  Future<String?> Function(RegExpMatch m) run, {
  bool aloud = false,
  bool unlessEntry = false,
}) => phonePageCommand(
  pattern,
  (m) async {
    final message = await run(m);
    return message == null ? null : VoiceReply(message);
  },
  aloud: aloud,
  unlessEntry: unlessEntry,
);

/// Wie [phoneCommand], kann aber auch eine Seite öffnen.
VoicePattern phonePageCommand(
  String pattern,
  Future<VoiceReply?> Function(RegExpMatch m) run, {
  bool aloud = false,
  bool unlessEntry = false,
}) => VoicePattern(
  RegExp(pattern, caseSensitive: false),
  (m, _) async {
    try {
      return await run(m);
    } on PlatformException catch (e) {
      return VoiceReply(e.message ?? 'Das hat nicht geklappt');
    }
  },
  aloud: aloud,
  unlessEntry: unlessEntry,
);
