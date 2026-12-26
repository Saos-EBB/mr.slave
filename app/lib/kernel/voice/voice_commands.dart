import 'package:timezone/timezone.dart' as tz;

import '../actions.dart';
import '../day.dart';
import '../entry.dart';
import '../plugin/plugin.dart';
import '../plugin/plugin_host.dart';
import 'parser.dart';
import 'speech.dart';
import 'voice.dart';

sealed class VoiceOutcome {
  const VoiceOutcome();
}

class VoiceDone extends VoiceOutcome {
  const VoiceDone(this.message, {this.undo, this.aloud = false});
  final String message;

  /// Vorlesen war verlangt, auch wenn die Stimme sonst aus ist.
  final bool aloud;
  final Future<void> Function()? undo;
}

/// Antwort der KI. Bleibt stehen, bis sie geschlossen wird.
class VoiceAnswer extends VoiceOutcome {
  const VoiceAnswer(this.question, this.answer);
  final String question;
  final String answer;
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

  /// So weit voraus sucht die Sprache nach einem Termin.
  static const _searchDays = 90;

  /// Diese Tage kennt die KI, heute mitgezählt.
  static const _agendaDays = 8;

  Future<VoiceOutcome> run(
    String text,
    tz.TZDateTime now, {
    QuestionAnswering? ai,
  }) async {
    final spoken = cleanSpoken(text);
    for (final plugin in _plugins.active) {
      for (final VoicePattern(:pattern, :run, :aloud) in plugin.voicePatterns) {
        final match = pattern.firstMatch(spoken);
        if (match == null) continue;
        final reply = await run(match, _plugins.contextFor(plugin));
        if (reply == null) continue;
        _actions.reload();
        final undo = reply.undo;
        return VoiceDone(
          reply.message,
          aloud: aloud,
          undo: undo == null
              ? null
              : () async {
                  await undo();
                  _actions.reload();
                },
        );
      }
    }
    final today = Day.fromDate(now);
    if (parseQuestion(text) case final question? when ai != null) {
      final answer = await ai.ask(question, context: await _agenda(now));
      return VoiceAnswer(question, answer);
    }
    switch (parseCommand(text, now)) {
      case CreateCommand(:final entry):
        await _actions.createEntry(entry, source: _source);
        return VoiceDone(createdText(entry, today), undo: _actions.undoLast);
      case CompleteCommand(:final query):
        return _complete(query, today);
      case MoveCommand(:final query, :final to):
        return _move(query, to, now);
      case DeleteCommand(:final query):
        return _delete(query, today);
      case null:
        return VoiceUnclear(spoken);
    }
  }

  Future<String> _agenda(tz.TZDateTime now) async {
    final today = Day.fromDate(now);
    return agendaText(now, {
      for (final day in [
        for (var i = 0; i < _agendaDays; i++) today.addDays(i),
      ])
        day: await _actions.occurrencesOn(day),
    });
  }

  Future<VoiceOutcome> _complete(String query, Day today) async {
    final matches = await _open(query, [today]);
    if (matches.length != 1) {
      return _notOne(matches, 'Heute nicht offen: $query');
    }
    final Occurrence(:entry, :day) = matches.single;
    await _actions.completeEntry(entry.id, day, source: _source);
    return VoiceDone('Erledigt: ${entry.title}', undo: _actions.undoLast);
  }

  Future<VoiceOutcome> _move(String query, When to, tz.TZDateTime now) async {
    final today = Day.fromDate(now);
    final matches = await _next(query, today);
    if (matches.length != 1) return _notOne(matches, 'Nicht gefunden: $query');
    final Occurrence(:entry, :day, :shownOn) = matches.single;
    if (entry.isSeries) {
      final toDay = to.date;
      if (toDay == null || to.time != null || to.slot != null) {
        return const VoiceNotFound(
          'Bei Serien kann ich nur den Tag verschieben',
        );
      }
      await _actions.moveOccurrence(entry.id, day, toDay, source: _source);
      return VoiceDone(
        'Verschoben: ${entry.title}, ${dayText(toDay, today)}',
        undo: _actions.undoLast,
      );
    }
    final newTime = to.time != null || to.slot != null;
    final moved = Entry(
      id: entry.id,
      title: entry.title,
      tag: entry.tag,
      kind: entry.kind,
      date: to.date ?? shownOn,
      time: newTime ? to.time : entry.time,
      slot: newTime ? to.slot : entry.slot,
      durationMin: entry.durationMin,
      // Ohne Uhrzeit gibt es keinen Zeitpunkt zum Erinnern.
      remindMin: newTime && to.time == null ? null : entry.remindMin,
      pluginRef: entry.pluginRef,
      note: entry.note,
    );
    if (moved.time case final time? when !moved.date!.at(time).isAfter(now)) {
      return const VoiceNotFound('Dieser Zeitpunkt ist schon vorbei');
    }
    await _actions.updateEntry(moved, source: _source);
    return VoiceDone(
      'Verschoben: ${whenText(moved, today)}',
      undo: _actions.undoLast,
    );
  }

  /// Bei Serien fällt nur das nächste Mal aus.
  Future<VoiceOutcome> _delete(String query, Day today) async {
    final matches = await _next(query, today);
    if (matches.length != 1) return _notOne(matches, 'Nicht gefunden: $query');
    final Occurrence(:entry, :day, :shownOn) = matches.single;
    if (entry.isSeries) {
      await _actions.skipOccurrence(entry.id, day, source: _source);
    } else {
      await _actions.deleteEntry(entry.id, source: _source);
    }
    final what = entry.isSeries ? 'Fällt aus' : 'Gelöscht';
    return VoiceDone(
      '$what: ${entry.title}, ${dayText(shownOn, today)}',
      undo: _actions.undoLast,
    );
  }

  /// Von jedem passenden Eintrag das nächste offene Mal.
  Future<List<Occurrence>> _next(String query, Day today) async {
    final days = [for (var i = 0; i < _searchDays; i++) today.addDays(i)];
    final first = <String, Occurrence>{};
    for (final o in await _open(query, days)) {
      first.putIfAbsent(o.entry.id, () => o);
    }
    return first.values.toList();
  }

  Future<List<Occurrence>> _open(String query, List<Day> days) async {
    final word = RegExp(
      '(?<![\\wäöüß])${RegExp.escape(query)}(?![\\wäöüß])',
      caseSensitive: false,
    );
    return [
      for (final day in days)
        for (final o in await _actions.occurrencesOn(day))
          if (!o.done && word.hasMatch(o.entry.title)) o,
    ];
  }

  static VoiceNotFound _notOne(List<Occurrence> matches, String none) =>
      VoiceNotFound(
        matches.isEmpty
            ? none
            : 'Nicht eindeutig: '
                  '${matches.map((o) => o.entry.title).join(', ')}',
      );
}
