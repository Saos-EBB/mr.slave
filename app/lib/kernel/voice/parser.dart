import 'package:timezone/timezone.dart' as tz;

import '../day.dart';
import '../entry.dart';

sealed class VoiceCommand {
  const VoiceCommand();
}

class CreateCommand extends VoiceCommand {
  const CreateCommand(this.entry);
  final Entry entry;
}

/// Abhaken. [query] ist der gesprochene Teil des Titels.
class CompleteCommand extends VoiceCommand {
  const CompleteCommand(this.query);
  final String query;
}

/// Verschieben. Was in [to] fehlt, bleibt wie es ist.
class MoveCommand extends VoiceCommand {
  const MoveCommand(this.query, this.to);
  final String query;
  final When to;
}

class DeleteCommand extends VoiceCommand {
  const DeleteCommand(this.query);
  final String query;
}

typedef When = ({Day? date, String? time, Slot? slot});

int parseNumber(String word) =>
    int.tryParse(word) ?? _numbers[word.toLowerCase()]!;

/// Versteht feste Satzmuster. `null`, sobald etwas nicht eindeutig ist: Lieber
/// das Formular öffnen als etwas Falsches eintragen.
VoiceCommand? parseCommand(String text, tz.TZDateTime now) {
  final spoken = cleanSpoken(text);
  final done = _completePattern.firstMatch(spoken);
  if (done != null) return CompleteCommand(_name(done[1]!));
  if (_movePattern.firstMatch(spoken) case final m?) {
    final when = _Sentence(m[2]!, now).toWhen();
    return when == null ? null : MoveCommand(_name(m[1]!), when);
  }
  if (_deletePattern.firstMatch(spoken) case final m?) {
    return DeleteCommand(_name(m[1]!));
  }
  if (_createPattern.firstMatch(spoken) case final m?) {
    final today = Entry(title: 'heute', date: Day.fromDate(now));
    final entry = parseEntry(m[1]!, now, like: today);
    return entry == null ? null : CreateCommand(entry);
  }
  final entry = parseEntry(spoken, now);
  return entry == null ? null : CreateCommand(entry);
}

/// Nur neue Einträge, `null` wie bei [parseCommand]. Fehlt der Tag, gilt der
/// von [like].
Entry? parseEntry(String text, tz.TZDateTime now, {Entry? like}) =>
    _Sentence(cleanSpoken(text), now).toEntry(like);

/// Die Frage für die KI, oder `null`. Ein Fragezeichen allein reicht nicht,
/// Whisper setzt es auch hinter "Zahnarzt morgen um 8".
String? parseQuestion(String text) {
  final spoken = cleanSpoken(text);
  if (_askPattern.firstMatch(spoken) case final m?) return m[1];
  return _questionPattern.hasMatch(spoken) ? spoken : null;
}

final _askPattern = RegExp(
  r'^frage?(?: mal)?(?: die)? (?:ki|k\.i\.|ai|gemma)[,:]? (.+)$',
  caseSensitive: false,
);

final _questionPattern = RegExp(
  r"^(?:(?:und|also|sag mir|weißt du),? )?"
  r'(?:was|wer|wen|wem|wessen|wie|wieso|weshalb|warum|wo|woher|wohin|wozu|'
  r'womit|wofür|wann|welche[mnrs]?|wieviele?)\b'
  r'|^(?:erklär|erzähl|übersetz)e?\b'
  r'|^(?:ist|sind|war|hat|hast|habe?|haben|kann|kannst|können|soll|sollte|'
  r'muss|darf|gibt|bin|wird)(?: ich| du| es| man| wir| sie| er)\b',
  caseSensitive: false,
);

/// "den Termin Zahnarzt" -> "Zahnarzt".
String _name(String spoken) => spoken.replaceFirst(
  RegExp(
    r'^(?:(?:der|die|das|den|meinen?) )?(?:(?:termin|eintrag) )?',
    caseSensitive: false,
  ),
  '',
);

/// Ohne Anführungszeichen, Satzzeichen am Ende und doppelte Leerzeichen. Der Punkt in "am 3.1."
/// gehört zum Datum und bleibt.
String cleanSpoken(String text) => text
    .replaceAll(RegExp('[»«„“”"]'), '')
    .trim()
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceFirst(RegExp(r'[!?,;]+$'), '')
    .replaceFirst(RegExp(r'(?<!\d\. ?\d{1,2})\.$'), '');

const _weekdays = {
  'montag': 1,
  'dienstag': 2,
  'mittwoch': 3,
  'donnerstag': 4,
  'freitag': 5,
  'samstag': 6,
  'sonnabend': 6,
  'sonntag': 7,
};
const _months = {
  'jänner': 1,
  'januar': 1,
  'februar': 2,
  'feber': 2,
  'märz': 3,
  'april': 4,
  'mai': 5,
  'juni': 6,
  'juli': 7,
  'august': 8,
  'september': 9,
  'oktober': 10,
  'november': 11,
  'dezember': 12,
};
const _numbers = {
  'ein': 1,
  'eins': 1,
  'eine': 1,
  'einer': 1,
  'zwei': 2,
  'drei': 3,
  'vier': 4,
  'fünf': 5,
  'sechs': 6,
  'sieben': 7,
  'acht': 8,
  'neun': 9,
  'zehn': 10,
  'elf': 11,
  'zwölf': 12,
  'fünfzehn': 15,
  'zwanzig': 20,
  'dreißig': 30,
  'vierzig': 40,
  'fünfundvierzig': 45,
};
const _slots = {
  'früh': Slot.morgen,
  'vormittag': Slot.morgen,
  'mittag': Slot.mittag,
  'nachmittag': Slot.nachmittag,
  'abend': Slot.abend,
};

final _weekday = _weekdays.keys.join('|');
final _month = _months.keys.join('|');

/// Monatsnamen, für Punkte wie in "3. Jänner".
final monthPattern = _month;
final _slot = _slots.keys.join('|');

/// Zahl als Ziffern oder Wort, für [parseNumber].
final numberPattern = '\\d{1,3}|${_numbers.keys.join('|')}';

const _wholeDurations = {
  'viertelstunde': 15,
  'halbe stunde': 30,
  'dreiviertelstunde': 45,
  'eineinhalb stunden': 90,
  'anderthalb stunden': 90,
};

final _durationPart =
    '(?:eine )?(?:${_wholeDurations.keys.join('|')})'
    '|(?:$numberPattern) ?(?:sekunden?|sek|minuten?|min|stunden?|std)';

/// Dauer wie "1 Stunde 30 Minuten", für [parseDuration].
final durationPattern =
    '(?:$_durationPart)(?:,? (?:und )?(?:$_durationPart))*(?![\\wäöüß])';

/// [text] muss auf [durationPattern] passen.
Duration parseDuration(String text) {
  var total = Duration.zero;
  for (final m in RegExp(
    '(${_wholeDurations.keys.join('|')})|($numberPattern) ?(sek|min|st)',
    caseSensitive: false,
  ).allMatches(text)) {
    if (m[1] case final whole?) {
      total += Duration(minutes: _wholeDurations[whole.toLowerCase()]!);
      continue;
    }
    final amount = parseNumber(m[2]!);
    total += switch (m[3]!.toLowerCase()) {
      'sek' => Duration(seconds: amount),
      'min' => Duration(minutes: amount),
      _ => Duration(hours: amount),
    };
  }
  return total;
}

/// Ganze Wörter. `\b` kennt keine Umlaute.
RegExp _words(String pattern) =>
    RegExp('(?<![\\wäöüß])(?:$pattern)(?![\\wäöüß])', caseSensitive: false);

final _completePattern = RegExp(
  r'^(.+?)(?: ist)? (?:erledigt|fertig|abgehakt|gemacht)$',
  caseSensitive: false,
);
final _movePattern = RegExp(
  r'^(?:verschiebe?|verlege?) (.+?) (?:auf|zu) (.+)$',
  caseSensitive: false,
);
final _deletePattern = RegExp(
  r'^(?:lösche?|streiche?) (.+)$',
  caseSensitive: false,
);
final _createPattern = RegExp(r'^eintrag[,:]? (.+)$', caseSensitive: false);
final _remindPattern = _words(
  '^(?:bitte )?erinner[en]? mich(?: bitte)?(?: daran)?'
  '|^(?:(?:neue|eine) )?erinnerung(?: für)?',
);
final _inPattern = _words('in ($numberPattern) (minuten?|stunden?)');
final _seriesPattern = _words(
  '(?:jeden (tag|(?:$_weekday)(?:(?:,? und |, )(?:jeden )?(?:$_weekday))*)'
  '|(täglich)|((?:$_weekday)s))',
);
final _datePattern = RegExp(
  '(?<![\\wäöüß])(?:am |den )?(?:($_weekday),? (?:den |dem )?)?'
  '(\\d{1,2})(?:[.,]? ?($_month)|\\. ?(\\d{1,2})\\.)(?: ?(\\d{4}))?(?![\\wäöüß])',
  caseSensitive: false,
);
final _relativePattern = _words(
  '(?:am |diesen |kommenden )?(heute|übermorgen|morgen|$_weekday)'
  '(?: ?($_slot))?',
);
final _slotPattern = _words(
  '(?:am |in der |zu )(morgen|$_slot)|(morgen|vormittag|mittag|nachmittag|abend)s',
);
final _timePattern = _words(
  '(?:um|ab) ($numberPattern)(?:[:.](\\d{2}))?(?: uhr(?: (\\d{1,2}))?)?'
  '|($numberPattern)(?:[:.](\\d{2}))? uhr(?: (\\d{1,2}))?',
);

/// Bleibt so etwas im Titel übrig, wurde eine Zeitangabe nicht verstanden.
final _leftover = RegExp(
  '${_words('uhr|minuten?|stunden?|tage?n?|wochen?|monate?n?|jahre?n?|halb|'
  'viertel|dreiviertel|jede[nrsm]?|nächste[nrsm]?|heute|morgen|übermorgen|'
  '$_weekday|$_month').pattern}'
  r'|\d+[.:]|(?<![\wäöüß])(?:um|in|ab) \d',
  caseSensitive: false,
);

class _Sentence {
  _Sentence(this._rest, this._now);

  String _rest;
  final tz.TZDateTime _now;

  Entry? toEntry(Entry? like) {
    final today = Day.fromDate(_now);
    // "Erinner mich um 8 an den Müll und um 10 an die Wäsche".
    final remind = _take(_remindPattern) != null || like?.remindMin != null;

    if (_take(_inPattern) case final m?) {
      final amount = parseNumber(m[1]!);
      final unit = m[2]!.toLowerCase().startsWith('m')
          ? const Duration(minutes: 1)
          : const Duration(hours: 1);
      // Auf die nächste volle Minute, sonst klingelt es zu früh.
      final at = _now.add(unit * amount).add(const Duration(seconds: 59));
      final title = _title(remind);
      if (title == null) return null;
      return Entry(
        title: title,
        date: Day.fromDate(at),
        time: _hhmm(at.hour, at.minute),
        remindMin: 0,
      );
    }

    var weekdays = const <int>{};
    if (_take(_seriesPattern) case final m?) weekdays = _seriesDays(m);
    final when = _takeWhen(today, withDay: weekdays.isEmpty);
    if (when == null) return null;
    var (:date, :time, :slot) = when;

    if (date == null && weekdays.isEmpty) {
      if (like != null) {
        date = like.date;
        weekdays = like.weekdays;
      } else if (time == null && slot == null) {
        return null;
      } else {
        date = today;
      }
    }
    if (date != null && time != null && !date.at(time).isAfter(_now)) {
      return null;
    }
    // Ohne Uhrzeit gibt es keinen Zeitpunkt zum Erinnern.
    if (remind && time == null) return null;

    final title = _title(remind);
    if (title == null) return null;
    return Entry(
      title: title,
      date: date,
      weekdays: weekdays,
      time: time,
      slot: slot,
      remindMin: remind ? 0 : null,
    );
  }

  /// Nur eine Zeitangabe, sonst `null`.
  When? toWhen() {
    final when = _takeWhen(Day.fromDate(_now), withDay: true);
    if (when == null || when == (date: null, time: null, slot: null)) {
      return null;
    }
    return RegExp(r'^[\s.,]*$').hasMatch(_rest) ? when : null;
  }

  /// Schneidet Tag und Zeit aus dem Satz. `null`, wenn eine Angabe nicht geht.
  When? _takeWhen(Day today, {required bool withDay}) {
    Day? date;
    Slot? slot;
    if (withDay) {
      if (_take(_datePattern) case final m?) {
        date = _explicitDate(m, today);
        if (date == null) return null;
      }
    }
    // "am Morgen" vor "morgen" im Sinn von nächster Tag.
    if (_take(_slotPattern) case final m?) {
      final word = (m[1] ?? m[2])!.toLowerCase();
      slot = word == 'morgen' ? Slot.morgen : _slots[word];
    }
    if (withDay && date == null) {
      if (_take(_relativePattern) case final m?) {
        date = _relativeDate(m[1]!.toLowerCase(), today);
        if (date == null) return null;
        if (m[2] case final word?) slot = _slots[word.toLowerCase()];
      }
    }

    String? time;
    if (_take(_timePattern) case final m?) {
      var hour = parseNumber((m[1] ?? m[4])!);
      final minute = int.parse(m[2] ?? m[3] ?? m[5] ?? m[6] ?? '0');
      final afternoon = slot == Slot.nachmittag || slot == Slot.abend;
      if (afternoon && hour < 12) hour += 12;
      if (hour > 23 || minute > 59) return null;
      time = _hhmm(hour, minute);
      slot = null;
    }
    return (date: date, time: time, slot: slot);
  }

  /// Schneidet den ersten Treffer aus dem Satz.
  RegExpMatch? _take(RegExp pattern) {
    final match = pattern.firstMatch(_rest);
    if (match != null) {
      _rest = _rest.replaceRange(match.start, match.end, ' ');
    }
    return match;
  }

  String? _title(bool remind) {
    if (_leftover.hasMatch(_rest)) return null;
    var title = _rest
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^[\s.,;:]+|[\s.,;:]+$'), '');
    if (remind) {
      title = title.replaceFirst(
        RegExp(
          r'^(?:an )?(?:(?:die|den|das|der|meine?n?) )?',
          caseSensitive: false,
        ),
        '',
      );
    }
    if (title.isEmpty) return null;
    return title[0].toUpperCase() + title.substring(1);
  }

  static Set<int> _seriesDays(RegExpMatch m) {
    final days = (m[1] ?? m[2] ?? m[3])!.toLowerCase();
    if (days == 'tag' || days == 'täglich') return {1, 2, 3, 4, 5, 6, 7};
    return {
      for (final MapEntry(key: name, value: day) in _weekdays.entries)
        if (days.contains(name)) day,
    };
  }

  static Day? _explicitDate(RegExpMatch m, Day today) {
    final day = int.parse(m[2]!);
    final month = _months[m[3]?.toLowerCase()] ?? int.parse(m[4]!);
    Day? inYear(int year) {
      final date = Day(year, month, day);
      final exists = date.utc.month == month && date.utc.day == day;
      return exists ? date : null;
    }

    final year = m[5];
    var date = inYear(year == null ? today.utc.year : int.parse(year));
    if (year == null && (date == null || date.utc.isBefore(today.utc))) {
      date = inYear(today.utc.year + 1);
    }
    if (date == null || date.utc.isBefore(today.utc)) return null;
    final weekday = _weekdays[m[1]?.toLowerCase()];
    return weekday == null || weekday == date.weekday ? date : null;
  }

  /// Der heutige Wochentag ist nicht eindeutig: heute oder in einer Woche.
  static Day? _relativeDate(String word, Day today) => switch (word) {
    'heute' => today,
    'morgen' => today.addDays(1),
    'übermorgen' => today.addDays(2),
    _ => switch ((_weekdays[word]! - today.weekday) % 7) {
      0 => null,
      final days => today.addDays(days),
    },
  };

  static String _hhmm(int hour, int minute) =>
      '${'$hour'.padLeft(2, '0')}:${'$minute'.padLeft(2, '0')}';
}
