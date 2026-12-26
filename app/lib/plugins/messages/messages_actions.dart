import '../../kernel/voice/synonyms.dart';

/// Andere Wörter für die Befehle des Moduls "Nachrichten".
/// Die Schlüssel heißen noch "phone.", weil daran die eigenen Wörter hängen.
const messagesActions = [
  SpokenAction(
    id: 'phone.write',
    label: 'WhatsApp schreiben',
    command: 'schreib …',
    // "Sag Mama, ich komme um 8".
    evenWithTime: true,
    takesRest: true,
    synonyms: [
      'gib … bescheid …',
      'schick … eine nachricht …',
      'schick … eine whatsapp …',
      'schreib … eine nachricht …',
      'nachricht an …',
      'whatsapp an …',
      'antwort …',
      'text …',
      'sag …',
    ],
  ),
  SpokenAction(
    id: 'phone.read',
    label: 'Nachrichten vorlesen',
    command: 'lies … vor',
    synonyms: ['… vorlesen', '… lesen', 'check …', '… abhören', 'hör … ab'],
  ),
  SpokenAction(
    id: 'phone.readAll',
    label: 'Alle Nachrichten vorlesen',
    command: 'lies nachrichten vor',
    synonyms: [
      'nachrichten',
      'nachrichten abhören',
      'neue nachrichten',
      'was steht in den nachrichten',
      'hab ich neue nachrichten',
      'hat wer geschrieben',
      'hat jemand geschrieben',
      'hat mir jemand geschrieben',
      'wer hat geschrieben',
      'wer hat mir geschrieben',
    ],
  ),
  SpokenAction(
    id: 'phone.mails',
    label: 'Mails vorlesen',
    command: 'lies mails vor',
    synonyms: [
      'mails',
      'neue mails',
      'welche mails sind neu',
      'welche mails neu',
      'welche neuen mails hab ich',
      'hab ich neue mails',
      'gibt es neue mails',
      'was ist in den mails',
    ],
  ),
  SpokenAction(
    id: 'phone.important',
    label: 'Neues zusammenfassen',
    command: 'fass alles zusammen',
    synonyms: [
      'was hab ich verpasst',
      'was ist wichtig',
      'ist was wichtiges dabei',
      'gibt es was wichtiges',
      "gibt's was wichtiges",
      'gibt es was neues',
      "gibt's was neues",
      'was gibt es neues',
      "was gibt's neues",
      'überblick',
      'zusammenfassung',
    ],
  ),
  SpokenAction(
    id: 'phone.summary',
    label: 'Chats oder Mails zusammenfassen',
    command: 'fass … zusammen',
    synonyms: ['… zusammenfassen', 'zusammenfassung von …', 'überblick über …'],
  ),
];
