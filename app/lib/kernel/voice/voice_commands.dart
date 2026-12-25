import 'package:timezone/timezone.dart' as tz;

import '../actions.dart';
import '../day.dart';
import '../entry.dart';
import '../plugin/plugin.dart';
import '../plugin/plugin_host.dart';
import 'parser.dart';
import 'speech.dart';

sealed class VoiceOutcome {
  const VoiceOutcome();
}

class VoiceDone extends VoiceOutcome {
  const VoiceDone(this.message, this.undo);
  final String message;
  final Future<void> Function() undo;
}

class VoiceNotFound extends VoiceOutcome {
  const VoiceNotFound(this.message);
  final String message;
}

/// Nicht sicher verstanden, der Text gehört ins Formular.
class VoiceUnclear extends VoiceOutcome {
  const VoiceUnclear(this.text);
  final String text;
}

/// Führt erkannten Text aus. Muster der Plugins kommen vor denen des Kernels.
class VoiceCommands {
  const VoiceCommands(this._actions, this._plugins);

  final EntryActions _actions;
  final PluginHost _plugins;

  static const _source = 'voice';

  Future<VoiceOutcome> run(String text, tz.TZDateTime now) async {
    final spoken = cleanSpoken(text);
    for (final plugin in _plugins.active) {
      for (final VoicePattern(:pattern, :run) in plugin.voicePatterns) {
        final match = pattern.firstMatch(spoken);
        if (match == null) continue;
        final reply = await run(match, _plugins.contextFor(plugin));
        _actions.reload();
        return VoiceDone(reply.message, () async {
          await reply.undo();
          _actions.reload();
        });
      }
    }
    final today = Day.fromDate(now);
    switch (parseCommand(text, now)) {
      case CreateCommand(:final entry):
        await _actions.createEntry(entry, source: _source);
        return VoiceDone(createdText(entry, today), _actions.undoLast);
      case CompleteCommand(:final query):
        return _complete(query, today);
      case null:
        return VoiceUnclear(spoken);
    }
  }

  Future<VoiceOutcome> _complete(String query, Day today) async {
    final word = RegExp(
      '(?<![\\wäöüß])${RegExp.escape(query)}(?![\\wäöüß])',
      caseSensitive: false,
    );
    final matches = [
      for (final Occurrence o in await _actions.occurrencesOn(today))
        if (!o.done && word.hasMatch(o.entry.title)) o,
    ];
    if (matches.length != 1) {
      return VoiceNotFound(
        matches.isEmpty
            ? 'Heute nicht offen: $query'
            : 'Nicht eindeutig: ${matches.map((o) => o.entry.title).join(', ')}',
      );
    }
    final Occurrence(:entry, :day) = matches.single;
    await _actions.completeEntry(entry.id, day, source: _source);
    return VoiceDone('Erledigt: ${entry.title}', _actions.undoLast);
  }
}
