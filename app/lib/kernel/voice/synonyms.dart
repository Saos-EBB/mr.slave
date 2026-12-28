import 'dart:convert';

import '../store.dart';

/// Ein Befehl und die Sätze, die dasselbe heißen. "…" steht für den Teil, der
/// jedes Mal anders ist.
class SpokenAction {
  const SpokenAction({
    required this.id,
    required this.label,
    required this.command,
    required this.synonyms,
    this.evenWithTime = false,
    this.takesRest = false,
  });

  /// Schlüssel der eigenen Wörter, bleibt fix.
  final String id;
  final String label;

  /// So versteht ihn miniclaw schon.
  final String command;
  final List<String> synonyms;

  /// `false`: Mit Tag oder Uhrzeit im Satz ist es ein Eintrag.
  final bool evenWithTime;

  /// Alles dahinter gehört dazu, auch weitere Befehle.
  final bool takesRest;
}

/// Die Befehle des Kernels. Die Reihenfolge zählt: "Vergiss nicht ..." ist mit
/// Uhrzeit eine Erinnerung, ohne ein Eintrag für heute.
const kernelActions = [
  SpokenAction(
    id: 'remind',
    label: 'Erinnern',
    command: 'erinner mich …',
    evenWithTime: true,
    synonyms: [
      'vergiss nicht …',
      'nicht vergessen …',
      'denk an …',
      'denk dran …',
      'sag mir bescheid …',
      'gib mir bescheid …',
      'meld dich …',
    ],
  ),
  SpokenAction(
    id: 'create',
    label: 'Eintragen',
    command: 'eintrag …',
    evenWithTime: true,
    synonyms: [
      'merk dir …',
      'merk die …',
      'notier …',
      'notier dir …',
      'schreib dir auf …',
      'schreib mir auf …',
      'trag … ein',
      'trag ein …',
      'setz … auf die liste',
      'pack … auf die liste',
      'tu … auf die liste',
      'schreib … auf die liste',
      '… auf die liste',
      'auf die liste …',
      'neuer eintrag …',
      'neuer termin …',
      'neue aufgabe …',
      'to-do …',
      'todo …',
      'vergiss nicht …',
      'nicht vergessen …',
      'denk an …',
      'denk dran …',
    ],
  ),
  SpokenAction(
    id: 'complete',
    label: 'Abhaken',
    command: '… erledigt',
    evenWithTime: true,
    synonyms: [
      'hab … gemacht',
      'hab … erledigt',
      'hab … fertig',
      'hab … geschafft',
      '… hab ich gemacht',
      '… hab ich erledigt',
      '… geschafft',
      '… ist durch',
      '… abhaken',
      // So schreibt Whisper "hak" auch.
      'hak … ab',
      'haa … ab',
      'hack … ab',
      'fertig mit …',
      'bin fertig mit …',
      'bin mit … fertig',
    ],
  ),
  SpokenAction(
    id: 'move',
    label: 'Verschieben',
    command: 'verschieb …',
    evenWithTime: true,
    synonyms: [
      'schieb …',
      'leg …',
      'änder …',
      '… verschieben',
      '… verlegen',
      '… schieben',
    ],
  ),
  SpokenAction(
    id: 'delete',
    label: 'Löschen',
    command: 'lösch …',
    synonyms: [
      '… löschen',
      '… streichen',
      '… absagen',
      '… stornieren',
      'sag … ab',
      'entfern …',
      'stornier …',
      'cancel …',
      'wirf … raus',
      'nimm … raus',
      'nimm … von der liste',
      'weg mit …',
    ],
  ),
  SpokenAction(
    id: 'ask',
    label: 'KI fragen',
    command: 'frag die ki …',
    evenWithTime: true,
    synonyms: ['ki …', 'gemma …', 'sag mal …'],
  ),
];

/// Macht aus Sätzen mit anderen Wörtern die Befehle, die miniclaw kennt.
class Synonyms {
  Synonyms([Map<String, String> own = const {}]) : _own = {...own};

  static const _key = 'synonyms';

  static Future<Synonyms> load() async {
    final synonyms = Synonyms();
    await synonyms.reload();
    return synonyms;
  }

  /// Wenn die andere Seite etwas geändert hat.
  Future<void> reload() async {
    final json = await Store.instance.read(_key);
    _own
      ..clear()
      ..addAll({
        if (json != null) ...Map<String, String>.from(jsonDecode(json) as Map),
      });
  }

  final Map<String, String> _own;
  final _patterns = <(String, bool), RegExp>{};

  /// Eigene Wörter zu einem Befehl, mit Beistrich getrennt.
  String own(SpokenAction action) => _own[action.id] ?? '';

  Future<void> save(Map<String, String> own) async {
    _own
      ..clear()
      ..addAll(own);
    await Store.instance.write(_key, jsonEncode(_own));
  }

  /// Der bekannte Befehl zu [spoken], oder `null`.
  /// [exactOnly]: nur Sätze ohne "…", etwa weil es eine Frage ist.
  /// [verbFirst]: "Fotos löschen" zählt nicht, "lösch Fotos" schon.
  String? rewrite(
    SpokenAction action,
    String spoken, {
    bool exactOnly = false,
    bool verbFirst = false,
  }) {
    final hasGap = action.command.contains('…');
    final own = this
        .own(action)
        .split(',')
        .map((s) => s.trim().replaceAll('...', '…'))
        .where((s) => s.replaceAll('…', '').trim().isNotEmpty);
    for (final phrase in own.followedBy(action.synonyms)) {
      if (verbFirst && phrase.startsWith('…')) continue;
      final pattern = _patterns[(phrase, hasGap)] ??= _compile(phrase, hasGap);
      final match = pattern.firstMatch(spoken);
      if (match == null) continue;
      if (match.groupCount == 0) return hasGap ? null : action.command;
      if (exactOnly || !hasGap) continue;
      final gap = [for (var i = 1; i <= match.groupCount; i++) match[i]!]
          .join(' ');
      return action.command.replaceFirst('…', gap);
    }
    return null;
  }

  /// Ob [spoken] schon der Befehl selbst ist.
  static bool isCommand(SpokenAction action, String spoken) =>
      _compile(action.command, true).hasMatch(spoken);

  /// "klingel … an" passt auch auf "Klingelt, Mama an".
  static RegExp _compile(String phrase, bool hasGap) {
    final text = hasGap && !phrase.contains('…') ? '$phrase …' : phrase;
    final words = text
        .replaceAll('…', ' … ')
        .trim()
        .split(RegExp(r'\s+'))
        .toList();
    final parts = [
      for (final (i, word) in words.indexed)
        if (word == '…')
          i == words.length - 1 ? '(.+)' : '(.+?)'
        else if (i == 0)
          // Whisper hängt an Befehle gern ein "e" oder "t".
          // Dahinter darf ein Füllwort stehen: "Klingel mal Mama an".
          '${RegExp.escape(word.replaceFirst(RegExp(r'e$'), ''))}[et]?'
              '(?:,? (?:mal|bitte|schnell))*'
        else if (word == 'hab')
          'habe?'
        else
          RegExp.escape(word),
    ];
    return RegExp('^${parts.join('[,:]? ')}\$', caseSensitive: false);
  }
}

/// Füllwörter am Anfang, ohne die der Satz dasselbe heißt.
String stripFillers(String spoken) {
  final plain = spoken
      .replaceFirst(_fillers, '')
      .replaceFirst(RegExp(r',? bitte$', caseSensitive: false), '')
      .replaceFirst(_iMust, '')
      .replaceFirstMapped(_dayIMust, (m) => '${m[1]} ');
  return plain.isEmpty ? spoken : plain;
}

/// "Kannst du ..." ist eine Bitte oder eine Frage. Ohne den Anfang lässt sich
/// prüfen, ob dahinter ein Befehl steht.
String stripPolite(String spoken) => spoken.replaceFirst(_polite, '');

final _fillers = RegExp(
  r'^(?:(?:ok|okay|hey|ey|äh+|ähm+|also|miniclaw|bitte|jetzt)[,.!]? )+',
  caseSensitive: false,
);
const _more = r'(?: (?:noch|auch|mal|jetzt|bitte|schnell|unbedingt))*';
final _iMust = RegExp(
  '^ich (?:muss|soll|sollte|will|möchte|(?=habe? ))$_more ?',
  caseSensitive: false,
);
final _dayIMust = RegExp(
  r'^((?:am )?(?:heute|morgen|übermorgen|\w+tag)(?: ?(?:früh|vormittag|mittag|'
  r'nachmittag|abend))?(?: um \S+(?: uhr)?)?) (?:muss|soll|sollte|will|möchte) '
  'ich$_more ',
  caseSensitive: false,
);
final _polite = RegExp(
  '^(?:kannst|könntest|würdest|magst) du(?: mir)?$_more ',
  caseSensitive: false,
);
