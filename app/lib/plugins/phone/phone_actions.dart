import '../../kernel/voice/synonyms.dart';

/// Andere Wörter für die Befehle des Moduls "Handy".
const phoneActions = [
  SpokenAction(
    id: 'phone.call',
    label: 'Anrufen',
    command: 'ruf … an',
    synonyms: [
      'ruf bei … an',
      'ruf … zurück',
      'klingel … an',
      'klingel bei … durch',
      'klingel bei …',
      'bimmel … an',
      'läut … an',
      'telefonier mit …',
      'wähl …',
      'verbind mich mit …',
      'mich mit … verbinden',
      'bei … anrufen',
      '… anklingeln',
    ],
  ),
  SpokenAction(
    id: 'phone.open',
    label: 'Öffnen',
    command: 'öffne …',
    synonyms: [
      'mach … auf',
      'start …',
      'geh auf …',
      'zeig mir …',
      '… öffnen',
      '… aufmachen',
      '… starten',
    ],
  ),
  SpokenAction(
    id: 'phone.search',
    label: 'Im Internet suchen',
    command: 'such nach …',
    synonyms: [
      'schau im internet nach …',
      'schau nach …',
      'recherchier …',
      'find … raus',
      'find …',
    ],
  ),
  SpokenAction(
    id: 'phone.alarm',
    label: 'Wecker',
    command: 'weck mich …',
    evenWithTime: true,
    synonyms: ['hol mich … aus dem bett', 'schmeiß mich … aus dem bett'],
  ),
  SpokenAction(
    id: 'phone.timer',
    label: 'Timer',
    command: 'timer …',
    evenWithTime: true,
    synonyms: ['eieruhr …', 'countdown …', 'stell die eieruhr auf …'],
  ),
];
