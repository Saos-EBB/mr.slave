import 'package:flutter/services.dart';

import '../plugin/plugin.dart';

/// Sprachbefehl, der etwas am Handy auslöst. Fehler von Android werden zur
/// Meldung. [run] gibt `null` zurück, wenn es doch nicht gemeint war.
VoicePattern phoneCommand(
  String pattern,
  Future<String?> Function(RegExpMatch m) run, {
  bool aloud = false,
  bool unlessEntry = false,
}) => VoicePattern(
  RegExp(pattern, caseSensitive: false),
  (m, _) async {
    try {
      final message = await run(m);
      return message == null
          ? null
          : (message: message, undo: null, details: null);
    } on PlatformException catch (e) {
      return (
        message: e.message ?? 'Das hat nicht geklappt',
        undo: null,
        details: null,
      );
    }
  },
  aloud: aloud,
  unlessEntry: unlessEntry,
);
