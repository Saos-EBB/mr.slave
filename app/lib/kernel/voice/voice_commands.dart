import 'package:flutter/widgets.dart' show Widget;
import 'package:timezone/timezone.dart' as tz;

import '../actions.dart';
import '../day.dart';
import '../entry.dart';
import '../plugin/plugin.dart';
import '../plugin/plugin_host.dart';
import 'parser.dart';
import 'sentences.dart';
import 'speech.dart';
import 'synonyms.dart';
import 'voice.dart';

sealed class VoiceOutcome {
  const VoiceOutcome();
}

class VoiceDone extends VoiceOutcome {
  const VoiceDone(
    this.message, {
    this.undo,
    this.aloud = false,
    this.unclear,
    this.page,
  });
  final String message;

  /// Vorlesen war verlangt, auch wenn die Stimme sonst aus ist.
  final bool aloud;

  /// Teil, der nicht sicher verstanden ist und ins Formular gehört.
  final String? unclear;

  /// Seite, die danach aufgeht.
  final Widget? page;
  final Future<void> Function()? undo;
}

/// Antwort der KI. Bleibt stehen, bis sie geschlossen wird.
class VoiceAnswer extends VoiceOutcome {
  const VoiceAnswer(this.question, this.answer, {this.details});
  final String question;
  final String answer;

  /// Wird nicht vorgelesen.
  final String? details;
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

/// Führt erkannten Text aus. Synonyme kommen vor dem genauen Wortlaut, Muster der Plugins kommen vor denen des Kernels.
class VoiceCommands {
  VoiceCommands(this._actions, this._plugins, {Synonyms? synonyms})
    : synonyms = synonyms ?? Synonyms();

  final EntryActions _actions;
  final PluginHost _plugins;
  final Synonyms synonyms;

  static const _source = 'voice';

  /// Nach einem Eintrag ist "... und Mama anrufen" noch einer.
  static final _endsWithVerb = RegExp(r' [a-zäöüß]+en$');

  /// So weit voraus sucht die Sprache nach einem Termin.
  static const _searchDays = 90;

  /// Diese Tage kennt die KI, heute mitgezählt.
  static const _agendaDays = 8;

  /// Alle Befehle mit Synonymen, für die Liste in den Einstellungen.
  List<SpokenAction> get spokenActions => [
    ...kernelActions,
    for (final plugin in _plugins.active) ...plugin.spokenActions,
  ];

  /// [heard] ohne die Verhörer, die schon bekannt sind.
  String correct(String heard) => _plugins.active.fold(
    _plugins.corrector?.correct(heard) ?? heard,
    (text, plugin) => plugin.hear(text),
  );

  /// Führt alle Aufgaben in [text] aus, eine nach der anderen.
  Future<VoiceOutcome> run(
    String text,
    tz.TZDateTime now, {
    QuestionAnswering? ai,
  }) async {
    final spoken = stripFillers(cleanSpoken(text));
    final parts = SentenceSplitter(
      meaning: (part, like) => _meaning(part, now, like),
      today: Entry(title: 'heute', date: Day.fromDate(now)),
    ).split(spoken);
    if (parts.length == 1) return _runPart(parts.single, now, ai);
    final outcomes = <VoiceOutcome>[];
    for (final part in parts) {
      try {
        outcomes.add(await _runPart(part, now, ai));
      } on VoiceException catch (e) {
        // Was davor schon passiert ist, soll trotzdem gemeldet werden.
        outcomes.add(VoiceNotFound(e.message));
      }
    }
    return _combine(outcomes);
  }

  static VoiceOutcome _combine(List<VoiceOutcome> outcomes) {
    final done = outcomes.whereType<VoiceDone>().toList();
    final undos = [for (final d in done.reversed) ?d.undo];
    final messages = [
      for (final outcome in outcomes)
        switch (outcome) {
          VoiceDone(:final message) || VoiceNotFound(:final message) => message,
          VoiceAnswer(:final answer) => answer,
          VoiceUnclear(:final text) => 'Nicht verstanden: $text',
        },
    ];
    final message = messages
        .map((m) => RegExp(r'[.!?]$').hasMatch(m) ? m : '$m.')
        .join(' ');
    final page = done.map((d) => d.page).nonNulls.firstOrNull;
    final answer = outcomes.whereType<VoiceAnswer>().lastOrNull;
    // Die Antwort bleibt stehen, bis sie geschlossen wird.
    if (answer != null && page == null) {
      return VoiceAnswer(answer.question, message, details: answer.details);
    }
    return VoiceDone(
      message,
      aloud: done.any((d) => d.aloud),
      page: page,
      unclear: [
        for (final outcome in outcomes)
          if (outcome is VoiceUnclear) outcome.text,
      ].firstOrNull,
      undo: undos.isEmpty
          ? null
          : () async {
              for (final undo in undos) {
                await undo();
              }
            },
    );
  }

  /// Dieselbe Reihenfolge wie in [_runPart], nur ohne etwas zu tun.
  Meaning? _meaning(String text, tz.TZDateTime now, Entry? like) {
    const command = (kind: MeaningKind.command, entry: null);
    Meaning? kernel(String text) => switch (parseCommand(text, now)) {
      CreateCommand(:final entry) => (kind: MeaningKind.entry, entry: entry),
      null => null,
      _ => command,
    };
    final spoken = stripFillers(text);
    final request = stripPolite(spoken);
    for (final (action, text) in _rewritten(spoken, now, like)) {
      if (action.takesRest) return (kind: MeaningKind.message, entry: null);
      if (!kernelActions.contains(action)) return command;
      if (kernel(text) case final found?) return found;
    }
    if (parseQuestion(request) != null) {
      return (kind: MeaningKind.question, entry: null);
    }
    for (final action in spokenActions.where((a) => a.takesRest)) {
      if (Synonyms.isCommand(action, request)) {
        return (kind: MeaningKind.message, entry: null);
      }
    }
    if (_matches(request, now, like).isNotEmpty) return command;
    if (kernel(spoken) case final found? when found.entry == null) return found;
    final entry = parseEntry(spoken, now, like: like);
    return entry == null ? null : (kind: MeaningKind.entry, entry: entry);
  }

  Future<VoiceOutcome> _runPart(
    Part part,
    tz.TZDateTime now,
    QuestionAnswering? ai,
  ) async {
    final (:text, :like) = part;
    final spoken = stripFillers(text);
    VoiceOutcome? missed;
    for (final (action, command) in _rewritten(spoken, now, like)) {
      final outcome = kernelActions.contains(action)
          ? await _runKernel(command, now, ai)
          : await _runPlugins(command, now, null, ai);
      switch (outcome) {
        case null:
          break;
        // Ein anderes Synonym kann besser passen.
        case VoiceNotFound():
          missed ??= outcome;
        default:
          return outcome;
      }
    }
    return await _runPlugins(stripPolite(spoken), now, like, ai) ??
        await _runPlugins(spoken, now, like, ai) ??
        await _runKernel(spoken, now, ai, like: like) ??
        missed ??
        VoiceUnclear(spoken);
  }

  /// Was [spoken] mit anderen Wörtern heißen kann.
  Iterable<(SpokenAction, String)> _rewritten(
    String spoken,
    tz.TZDateTime now,
    Entry? like,
  ) sync* {
    final request = stripPolite(spoken);
    final isQuestion = parseQuestion(request) != null;
    final isEntry = parseEntry(request, now) != null;
    for (final action in spokenActions) {
      if (isEntry && !action.evenWithTime) continue;
      final command = synonyms.rewrite(
        action,
        request,
        exactOnly: isQuestion,
        // "Morgen Küche putzen und Fotos löschen" sind zwei Einträge.
        verbFirst: like != null && !action.evenWithTime,
      );
      if (command != null) yield (action, command);
    }
  }

  /// Befehle der Plugins, die auf [spoken] passen.
  Iterable<(MiniclawPlugin, VoicePattern, RegExpMatch)> _matches(
    String spoken,
    tz.TZDateTime now,
    Entry? like,
  ) sync* {
    for (final plugin in _plugins.active) {
      for (final pattern in plugin.voicePatterns) {
        final match = pattern.pattern.firstMatch(spoken);
        if (match == null) continue;
        if (pattern.unlessEntry &&
            (parseCommand(spoken, now) != null ||
                like != null && _endsWithVerb.hasMatch(spoken))) {
          continue;
        }
        yield (plugin, pattern, match);
      }
    }
  }

  Future<VoiceOutcome?> _runPlugins(
    String spoken,
    tz.TZDateTime now,
    Entry? like,
    QuestionAnswering? ai,
  ) async {
    for (final (plugin, pattern, match) in _matches(spoken, now, like)) {
      final reply = await pattern.run(
        match,
        _plugins.contextFor(plugin, ai: ai),
      );
      if (reply == null) continue;
      _actions.reload();
      if (reply.details case final details?) {
        return VoiceAnswer(spoken, reply.message, details: details);
      }
      final undo = reply.undo;
      return VoiceDone(
        reply.message,
        aloud: pattern.aloud,
        page: reply.page,
        undo: undo == null
            ? null
            : () async {
                await undo();
                _actions.reload();
              },
      );
    }
    return null;
  }

  /// `null`, wenn nichts passt.
  Future<VoiceOutcome?> _runKernel(
    String spoken,
    tz.TZDateTime now,
    QuestionAnswering? ai, {
    Entry? like,
  }) async {
    final today = Day.fromDate(now);
    if (parseQuestion(spoken) case final question? when ai != null) {
      final answer = await ai.ask(question, context: await _agenda(now));
      return VoiceAnswer(question, answer);
    }
    final command = switch (parseCommand(spoken, now)) {
      CreateCommand() || null when like != null => switch (parseEntry(
        spoken,
        now,
        like: like,
      )) {
        final entry? => CreateCommand(entry),
        null => null,
      },
      final command => command,
    };
    switch (command) {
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
        return null;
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
