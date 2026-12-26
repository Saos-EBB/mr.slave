import '../entry.dart';
import 'parser.dart';

enum MeaningKind {
  entry,
  command,

  /// Geht bis zum Ende: Auch in der Frage und in der Nachricht kommt "und" vor.
  question,
  message,
}

/// Was ein Teil des Satzes heißt. [entry] nur bei [MeaningKind.entry].
typedef Meaning = ({MeaningKind kind, Entry? entry});

/// Ein Teil und der Eintrag davor, von dem er den Tag übernimmt.
typedef Part = ({String text, Entry? like});

/// Teilt "Ruf Mama an und morgen um 8 Zahnarzt" in seine Aufgaben. Geteilt wird
/// nur, wenn jeder Teil für sich verstanden wird. Sonst bleibt der Satz ganz:
/// "Milch und Brot kaufen" ist eine Aufgabe.
class SentenceSplitter {
  SentenceSplitter({required this.meaning, required this.today});

  /// `null`: nicht verstanden.
  final Meaning? Function(String text, Entry? like) meaning;

  /// Tag für Teile nach "dann", vor denen kein Eintrag steht.
  final Entry today;

  final _tried = <(int, String?), List<Part>?>{};

  static final _joint = RegExp(
    r'[.!?;,]? (?:und )?(dann|danach|anschließend|außerdem)(?: noch| auch)? '
    r'|(?<=[a-zäöüß]{3})[.!?;] (?:und )?'
    // "um 9. Mach ...", aber nicht "am 3. Jänner".
    '|(?<=\\d)\\. (?!\\d|$monthPattern)'
    r'|,? und (?:noch |auch )?'
    r'|, ',
    caseSensitive: false,
  );
  static final _length = RegExp(durationPattern, caseSensitive: false);
  static final _startsWithTime = RegExp(
    r'^(?:um|ab|am|in|heute|morgen|übermorgen|jeden|\w+tags?) ',
    caseSensitive: false,
  );

  List<Part> split(String text) =>
      _split(text, null, null) ?? [(text: text, like: null)];

  /// [previous] ist der letzte Eintrag davor, auch wenn ein Befehl dazwischen
  /// steht.
  List<Part>? _split(String rest, Entry? previous, Match? joint) {
    final key = (rest.length, previous?.title);
    if (_tried.containsKey(key)) return _tried[key];
    return _tried[key] = _find(rest, previous, joint);
  }

  List<Part>? _find(String rest, Entry? previous, Match? joint) {
    final like = previous ?? (joint?[1] == null ? null : today);
    final lengths = _length.allMatches(rest).toList();
    for (final next in _joint.allMatches(rest)) {
      // "1 Stunde und 30 Minuten" gehört zusammen.
      if (lengths.any((l) => l.start < next.end && next.start < l.end)) {
        continue;
      }
      final text = rest.substring(0, next.start);
      final found = meaning(text, like);
      if (found == null || !_fits(text, found, previous, joint)) continue;
      if (found.kind == MeaningKind.message) break;
      if (found.kind == MeaningKind.question) continue;
      final others = _split(
        rest.substring(next.end),
        found.entry ?? previous,
        next,
      );
      if (others != null) return [(text: text, like: like), ...others];
    }
    final found = meaning(rest, like);
    return found != null && _fits(rest, found, previous, joint)
        ? [(text: rest, like: like)]
        : null;
  }

  /// Ob [found] nach [previous] wirklich etwas Neues anfängt.
  bool _fits(String text, Meaning found, Entry? previous, Match? joint) {
    if (joint == null || joint[1] != null) return true;
    final entry = found.entry;
    if (found.kind == MeaningKind.question) return joint[0] != ', ';
    if (entry == null || previous == null) return true;
    bool hasTime(Entry e) => e.time != null || e.slot != null;
    if (_startsWithTime.hasMatch(text)) return true;
    // "Essen morgen mit Anna und Max um 19 Uhr" ist eine Aufgabe.
    if (hasTime(entry)) return hasTime(previous);
    return !hasTime(previous) && _isTask(previous.title) && _isTask(text);
  }

  /// "Küche putzen" und "Müll raus", aber nicht "frische Milch": Am Ende steht
  /// ein Wort, das Whisper kleinschreibt.
  static bool _isTask(String title) =>
      RegExp(r' [a-zäöü][\wäöüß]*$').hasMatch(title);
}
