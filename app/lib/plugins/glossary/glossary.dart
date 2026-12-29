import 'dart:convert';

import '../../kernel/voice/parser.dart';
import '../../kernel/store.dart';

/// [whole]: gilt nur, wenn der ganze Satz so gehört wurde.
typedef Correction = ({String heard, String meant, bool whole});

/// Was Whisper falsch hört und was gemeint war.
class Glossary {
  Glossary([Iterable<Correction> corrections = const []])
    : _corrections = [...corrections];

  static const _key = 'glossary';

  static Future<Glossary> load() async {
    final glossary = Glossary();
    await glossary.reload();
    return glossary;
  }

  /// Wenn die andere Seite etwas geändert hat.
  Future<void> reload() async {
    final json = await Store.instance.read(_key);
    _corrections
      ..clear()
      ..addAll([
        if (json != null)
          for (final row
              in (jsonDecode(json) as List).cast<Map<String, Object?>>())
            (
              heard: row['heard']! as String,
              meant: row['meant']! as String,
              whole: row['whole']! as bool,
            ),
      ]);
  }

  final List<Correction> _corrections;

  /// Neueste zuerst.
  List<Correction> get corrections => _corrections.reversed.toList();

  /// Ersetzt eine ältere Korrektur für dasselbe.
  Future<void> add(Correction correction) {
    _corrections
      ..removeWhere(
        (c) =>
            c.whole == correction.whole &&
            _plain(c.heard) == _plain(correction.heard),
      )
      ..add(correction);
    return _save();
  }

  Future<void> remove(Correction correction) {
    _corrections.remove(correction);
    return _save();
  }

  Future<void> _save() => Store.instance.write(
    _key,
    jsonEncode([
      for (final (:heard, :meant, :whole) in _corrections)
        {'heard': heard, 'meant': meant, 'whole': whole},
    ]),
  );

  /// Ganze Sätze gehen vor einzelnen Wörtern. Was eine Korrektur einsetzt,
  /// ändert keine zweite mehr.
  String correct(String heard) {
    final sentence = _plain(heard);
    for (final c in _corrections) {
      if (c.whole && _plain(c.heard) == sentence) return c.meant;
    }
    final words = {
      for (final c in _corrections)
        if (!c.whole) _plain(c.heard): c.meant,
    };
    if (words.isEmpty) return heard;
    // Lange zuerst, sonst gewinnt "Haa" vor "Haa Küche".
    final longest = words.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    return heard.replaceAllMapped(
      RegExp(
        '(?<![\\wäöüß])(?:${longest.map(RegExp.escape).join('|')})'
        '(?![\\wäöüß])',
        caseSensitive: false,
      ),
      (m) => words[_plain(m[0]!)]!,
    );
  }

  static String _plain(String text) => cleanSpoken(text).toLowerCase();
}

/// Die Stelle, an der sich beide Sätze unterscheiden, oder `null`, wenn dort
/// nur etwas fehlt oder dazukam.
({String heard, String meant})? difference(String heard, String meant) {
  final a = cleanSpoken(heard).split(' ');
  final b = cleanSpoken(meant).split(' ');
  bool same(String x, String y) => x.toLowerCase() == y.toLowerCase();
  while (a.isNotEmpty && b.isNotEmpty && same(a.first, b.first)) {
    a.removeAt(0);
    b.removeAt(0);
  }
  while (a.isNotEmpty && b.isNotEmpty && same(a.last, b.last)) {
    a.removeLast();
    b.removeLast();
  }
  if (a.isEmpty || b.isEmpty) return null;
  String join(List<String> words) =>
      words.join(' ').replaceFirst(RegExp(r'[.,:;!?]+$'), '');
  return (heard: join(a), meant: join(b));
}

/// Wörter und Zahlen, die sonst meistens stimmen. "die" darf nicht überall zu
/// "dir" werden.
bool isCommon(String words) =>
    RegExp(r'\d').hasMatch(words) || _common.contains(words.toLowerCase());

const _common = {
  ...['der', 'die', 'das', 'den', 'dem', 'des', 'ein', 'eine', 'einen'],
  ...['einem', 'einer', 'ich', 'du', 'er', 'sie', 'es', 'wir', 'ihr', 'mir'],
  ...['mich', 'dir', 'dich', 'mein', 'meine', 'meinen', 'meiner', 'und'],
  ...['oder', 'aber', 'dann', 'um', 'am', 'im', 'in', 'an', 'auf', 'aus'],
  ...['ab', 'bei', 'mit', 'von', 'zu', 'zum', 'zur', 'für', 'nach', 'vor'],
  ...['ist', 'sind', 'war', 'hab', 'habe', 'hat', 'nicht', 'kein', 'keine'],
  ...['was', 'wer', 'wie', 'wo', 'wann', 'heute', 'morgen', 'uhr', 'mal'],
  ...['noch', 'schon', 'so', 'ja', 'nein', 'bitte', 'jetzt', 'mach', 'ruf'],
};
