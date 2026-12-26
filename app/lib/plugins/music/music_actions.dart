import '../../kernel/voice/synonyms.dart';

/// Andere Wörter für die Befehle des Moduls "Musik".
/// Die Schlüssel heißen noch "phone.", weil daran die eigenen Wörter hängen.
const musicActions = [
  SpokenAction(
    id: 'phone.pause',
    label: 'Musik aus',
    command: 'pause',
    synonyms: [
      'ruhe',
      'mucke aus',
      'mach die mucke aus',
      'halt die musik an',
      'musik stopp',
      'musik ausmachen',
      'die musik ausmachen',
    ],
  ),
  SpokenAction(
    id: 'phone.resume',
    label: 'Musik weiter',
    command: 'musik weiter',
    synonyms: ['mach weiter', 'mucke weiter', 'weiter gehts', "weiter geht's"],
  ),
  SpokenAction(
    id: 'phone.next',
    label: 'Nächstes Lied',
    command: 'nächstes lied',
    synonyms: [
      'skip',
      'überspringen',
      'anderes lied',
      'nächster song',
      'nächster track',
      'das nächste',
    ],
  ),
  SpokenAction(
    id: 'phone.previous',
    label: 'Voriges Lied',
    command: 'voriges lied',
    synonyms: ['lied zurück', 'ein lied zurück', 'das lied davor'],
  ),
  SpokenAction(
    id: 'phone.music',
    label: 'Musik an',
    command: 'spiel musik',
    synonyms: [
      'mucke',
      'mucke an',
      'mach mucke',
      'mach mucke an',
      'mach die mucke an',
      'leg musik auf',
      'dreh die musik auf',
      'musik anmachen',
    ],
  ),
  SpokenAction(
    id: 'phone.play',
    label: 'Lied spielen',
    command: 'spiel …',
    synonyms: ['leg … auf', 'lass … laufen', '… hören', '… abspielen'],
  ),
];
