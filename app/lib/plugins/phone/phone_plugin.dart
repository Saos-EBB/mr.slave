import 'package:flutter/services.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../kernel/day.dart';
import '../../kernel/partner.dart';
import '../../kernel/plugin/plugin.dart';
import '../../kernel/voice/parser.dart';
import '../../kernel/voice/synonyms.dart';
import 'phone.dart';
import 'phone_actions.dart';

/// Sprachbefehle, die das Handy selbst ausführt.
class PhonePlugin extends MiniclawPlugin {
  PhonePlugin({
    required this.partner,
    this.phone = const Phone(),
    this.now = _now,
  });

  final Partner partner;

  final Phone phone;
  final tz.TZDateTime Function() now;

  static tz.TZDateTime _now() => tz.TZDateTime.now(vienna);

  static const _whatsApp = 'com.whatsapp';
  static const _browser = 'com.brave.browser';
  static const _saosYt = 'dev.saos.yt';

  /// Was Whisper aus "Timer" macht. Zählt nur, wenn sonst nichts im Satz steht.
  static const _misheardTimer =
      'teimer?|taimer?|teimen?|time[nrs]?|timing|teilen?|teiler|keimen?|keine|'
      'keiner|theme|thema|team|daimler|tamer';

  /// Etwa eine Minute Vorlesen.
  static const _maxSpoken = 900;

  /// Zeichen für das Modell. Es liest höchstens 4096 Wortteile auf einmal.
  static const _maxSummarized = 7000;
  static const _maxMessage = 600;

  static const _allowFirst =
      'Bitte miniclaw in dieser Liste einschalten, dann nochmal fragen';

  @override
  String get id => 'phone';

  @override
  String get name => 'Handy';

  @override
  List<SpokenAction> get spokenActions => phoneActions;

  @override
  List<VoicePattern> get voicePatterns => [
    // Whisper schreibt "ruf" auch als "ruft" oder klebt den Namen dran.
    _command(
      r'^(?:bitte )?ruf(?:[et]? |-)?(?:(?:bitte|mal|jetzt),? )*(.+?) an$',
      _call,
    ),
    _command(
      r'^(?:(?:kannst du|ich (?:will|möchte|muss)|bitte|jetzt) )*'
      r'(.+?) (?:bitte )?anrufen$',
      _callIfKnown,
      unlessEntry: true,
    ),
    _command(r'^(?:anruf|telefonat) (?:bei|an|mit) (.+)$', _call),
    _command(
      r'^(?:lies|lese|les)(?: mir)?(?: bitte)?(?: meine| die)?(?: neuen?)? '
      r'(?:whats ?app|nachrichten)(?:[- ]?nachrichten)?(?: vor)?$',
      _readMessages,
      aloud: true,
    ),
    VoicePattern(
      RegExp(r'^fass[et]? (.+) zusammen$', caseSensitive: false),
      _summarize,
    ),
    _command(
      r'^(?:schreibe?|schicke?),? (?:bitte )?(?:eine )?'
      r'(?:(?:whats ?app|nachricht)(?:[- ]nachricht)? )?(?:an )?(.+)$',
      _writeMessage,
    ),
    // Musik läuft immer über SAOS YT.
    for (final (pattern, key, message) in const [
      (
        r'(?:(?:musik|lied)[- ]?)?(?:pause|stopp?)|(?:pausiere?|stoppe?) (?:die )?'
            r'musik|(?:mach )?(?:die )?musik (?:aus|anhalten)',
        MediaKey.pause,
        'Musik ist aus',
      ),
      (
        r'(?:musik[- ]?)?weiter(?:spielen)?|spiele? weiter',
        MediaKey.play,
        'Musik läuft weiter',
      ),
      (
        r'(?:spiele? )?(?:das )?nächste[sr]? (?:lied|song|musik)',
        MediaKey.next,
        'Nächstes Lied',
      ),
      (
        r'(?:spiele? )?(?:das )?(?:vorige|letzte)[sr]? (?:lied|song|musik)',
        MediaKey.previous,
        'Voriges Lied',
      ),
    ])
      _command('^(?:$pattern)\$', (_) async {
        await phone.pressMediaKey(key);
        return message;
      }),
    _command(
      r'^(?:(?:spiele?|mach)[- ]?(?:mir )?(?:bitte )?(?:die |etwas )?)?'
      r'musik(?: (?:an|ab))?$',
      (_) => _openMusic(),
    ),
    _command(
      r'^spiele? (?:mir )?(?:bitte )?(?:(?:das |den )?(?:lied|song|titel) )?'
      r'(.+?)(?: ab)?$',
      // "Spiel mit dem Kleinen morgen um 10".
      _playTitle,
      unlessEntry: true,
    ),
    _command(
      r'^(?:öffne|geh auf) (?:https?://)?(?:www\.|m\.|music\.)?youtube\.com$',
      (_) => _openMusic(),
    ),
    for (final (pattern, app, name) in const [
      ('whats ?app', _whatsApp, 'WhatsApp'),
      ('browser|brave|internet', _browser, 'Der Browser'),
    ])
      _command('^(?:(?:öffne|starte) (?:den |das )?(?:$pattern)'
          '|mach (?:den |das )?(?:$pattern) auf)\$', (_) async {
        await phone.openApp(app);
        return '$name ist offen';
      }),
    // Whisper schreibt den Namen nach Gehör.
    _command(
      r'^(?:öffne|starte) (?:die )?(?:saos|saus|sauce|chaos|youtube|yt)'
      r'(?:[- ](?:yt|youtube|app))*$',
      (_) => _openMusic(),
    ),
    _command(r'^(?:öffne|geh auf|zeig(?: mir)?) (?:https?://)?'
        r'((?:[a-z0-9äöüß-]+\.)+[a-z]{2,})(?: im browser)?$', (m) async {
      await phone.openUrl(Uri.https(m[1]!.toLowerCase()));
      return '${m[1]} ist offen';
    }),
    _command(r'^(?:suche?|google|googel) (?:bitte )?'
        r'(?:im (?:browser|internet|netz) )?(?:nach )?(.+)$', (m) async {
      await phone.openUrl(
        Uri.https('search.brave.com', '/search', {'q': m[1]}),
      );
      return 'Suche nach ${m[1]}';
    }),
    _command(
      '^(?:weckt? mich|(?:stelle? |mach |setze? )?(?:mir )?(?:bitte )?'
      '(?:einen |den )?(?:wecker|alarm)(?: stellen)?)'
      '(?: (?:auf|für))?(?: (morgen)(?: früh)?)?(?: (?:um|auf))? '
      '(halb )?($numberPattern)(?:[:.](\\d{2}))?(?: uhr(?: (\\d{1,2}))?)?'
      r'(?: stellen)?$',
      _setAlarm,
    ),
    _command(
      '^(?=.*(?<![\\wäöüß])timer(?![\\wäöüß])).*?($durationPattern)',
      _setTimer,
    ),
    _command(
      '^(?:(?:stelle?|mach|starte|setze?) (?:mir )?(?:bitte )?(?:einen )?)?'
      '(?:(?:$_misheardTimer) )?(?:auf |für |von |in )?($durationPattern)'
      '(?:[ -](?:$_misheardTimer))?(?: stellen)?\$',
      _setTimer,
    ),
  ];

  VoicePattern _command(
    String pattern,
    Future<String?> Function(RegExpMatch m) run, {
    bool aloud = false,
    bool unlessEntry = false,
  }) => VoicePattern(
    RegExp(pattern, caseSensitive: false),
    (m, _) async {
      try {
        final message = await run(m);
        return message == null
            ? null
            : (message: message, undo: null, details: null);
      } on PlatformException catch (e) {
        return (
          message: e.message ?? 'Das hat nicht geklappt',
          undo: null,
          details: null,
        );
      }
    },
    aloud: aloud,
    unlessEntry: unlessEntry,
  );

  Future<String> _openMusic() async {
    await phone.openApp(_saosYt);
    return 'SAOS YT ist offen';
  }

  Future<String?> _playTitle(RegExpMatch m) async {
    await phone.playSearch(_saosYt, m[1]!);
    return 'Spiele ${m[1]}';
  }

  List<Contact> _find(List<Contact> contacts, String spoken) =>
      findContact(contacts, partner.isCalled(spoken) ? partner.name : spoken);

  /// Einen Namen wie "<3" kann niemand vorlesen.
  String _spokenName(String name) =>
      partner.nicknames.isNotEmpty &&
          name.toLowerCase() == partner.name.toLowerCase()
      ? partner.nicknames.split(',').first.trim()
      : name;

  Future<String> _call(RegExpMatch m) async {
    final found = _find(await phone.contacts(), m[1]!);
    if (found.length != 1) return _unclear(m[1]!, found);
    await phone.dial(found.single.number);
    return '${_spokenName(found.single.name)}, zum Anrufen auf Grün tippen';
  }

  /// Ohne passenden Kontakt ist "Zahnarzt anrufen" kein Anruf.
  Future<String?> _callIfKnown(RegExpMatch m) async {
    return _find(await phone.contacts(), m[1]!).isEmpty ? null : _call(m);
  }

  Future<String?> _writeMessage(RegExpMatch m) async {
    final contacts = await phone.contacts();
    final words = m[1]!.split(' ');
    // Der Name kann mehrere Wörter haben, der längste Treffer gilt.
    for (var n = words.length < 4 ? words.length : 4; n > 0; n--) {
      final name = words.take(n).join(' ').replaceFirst(RegExp(r'[,:]$'), '');
      final found = _find(contacts, name);
      if (found.isEmpty) continue;
      if (found.length > 1) return _unclear(name, found);
      final text = words
          .skip(n)
          .join(' ')
          .replaceFirst(
            RegExp(
              r'^(?:(?:auf|per|über) whats ?app)?[,:]? ?',
              caseSensitive: false,
            ),
            '',
          );
      await phone.openUrl(
        Uri.https('wa.me', '/${internationalNumber(found.single.number)}', {
          if (text.isNotEmpty)
            'text': text[0].toUpperCase() + text.substring(1),
        }),
        app: _whatsApp,
      );
      return 'Nachricht an ${_spokenName(found.single.name)}, bitte prüfen und senden';
    }
    // "Schreib Bewerbung morgen um 8" ist ein Eintrag, keine Nachricht.
    final meant = RegExp('whats ?app|nachricht', caseSensitive: false);
    return meant.hasMatch(m[0]!)
        ? 'Kein Kontakt gefunden: ${words.first}'
        : null;
  }

  String _spokenMessage(String message) {
    final sender = message.split(': ').first;
    return _spokenName(sender) + message.substring(sender.length);
  }

  Future<String> _readMessages(RegExpMatch _) async {
    final messages = (await phone.whatsAppMessages())
        ?.map(_spokenMessage)
        .toList();
    if (messages == null) {
      return _allowFirst;
    }
    if (messages.isEmpty) return 'Keine neuen WhatsApp-Nachrichten';
    final text = [
      for (final m in messages) RegExp(r'[.!?]$').hasMatch(m) ? m : '$m.',
    ].join(' ');
    return text.length <= _maxSpoken
        ? text
        : '${text.substring(0, _maxSpoken)} und so weiter';
  }

  /// "alles", "meine Mails", "die Chats von Mama". Nur was noch als
  /// Benachrichtigung da ist.
  Future<VoiceReply?> _summarize(RegExpMatch m, PluginContext context) async {
    VoiceReply say(String message, {String? details}) =>
        (message: message, undo: null, details: details);
    final wanted = m[1]!;
    bool mentions(String pattern) =>
        RegExp(pattern, caseSensitive: false).hasMatch(wanted);
    final apps = {
      if (mentions('mail|post')) MessageApp.gmail,
      if (mentions('whats ?app|chat')) MessageApp.whatsApp,
      if (mentions('telegram|chat')) MessageApp.telegram,
      if (mentions(r'\bsms\b')) MessageApp.sms,
    };
    if (apps.isEmpty && !mentions('nachricht|alles|neue|wichtig')) return null;
    final sender = RegExp(
      r'\b(?:von|mit) (.+)$',
      caseSensitive: false,
    ).firstMatch(wanted)?[1];

    final List<PhoneMessage>? all;
    try {
      all = await phone.messages();
    } on PlatformException catch (e) {
      return say(e.message ?? 'Das hat nicht geklappt');
    }
    if (all == null) return say(_allowFirst);
    final lines = [
      for (final message in all)
        if (apps.isEmpty || apps.contains(message.app))
          if (sender == null || _isFrom(message, sender)) _line(message),
    ];
    if (lines.isEmpty) return say('Dazu gibt es nichts Neues');
    // Die neuesten zählen, wenn nicht alle hineinpassen.
    var start = lines.length;
    for (var length = 0; start > 0; start--) {
      length += lines[start - 1].length + 1;
      if (length > _maxSummarized) break;
    }
    final text = lines.skip(start).join('\n');
    final ai = context.ai;
    if (ai == null) return say('Die KI am Laptop ist nicht verbunden');
    final skipped = start == 0 ? '' : ' $start ältere fehlen.';
    return say('${await ai.summarize(text)}$skipped', details: text);
  }

  bool _isFrom(PhoneMessage message, String spoken) {
    final wanted = partner.isCalled(spoken) ? partner.name : spoken;
    return message.sender.toLowerCase().contains(wanted.toLowerCase());
  }

  String _line(PhoneMessage message) {
    String two(int n) => '$n'.padLeft(2, '0');
    final at = tz.TZDateTime.from(message.time, vienna);
    final text = message.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return '${message.app.label} ${at.day}.${at.month}. '
        '${two(at.hour)}:${two(at.minute)}, ${_spokenName(message.sender)}: '
        '${text.length <= _maxMessage ? text : '${text.substring(0, _maxMessage)} ...'}';
  }

  Future<String> _setAlarm(RegExpMatch m) async {
    var hour = parseNumber(m[3]!);
    var minute = int.parse(m[4] ?? m[5] ?? '0');
    if (m[2] != null) {
      hour = (hour - 1) % 24;
      minute = 30;
    }
    if (hour > 23 || minute > 59) return 'Diese Uhrzeit gibt es nicht';
    final time = '${'$hour'.padLeft(2, '0')}:${'$minute'.padLeft(2, '0')}';
    // Die Uhr nimmt immer das nächste Mal, an dem es so spät ist.
    final isToday = Day.fromDate(now()).at(time).isAfter(now());
    if (m[1] != null && isToday) {
      return 'Der Wecker geht nur für die nächsten 24 Stunden';
    }
    await phone.setAlarm(hour, minute);
    return 'Wecker gestellt: ${isToday ? 'heute' : 'morgen'} $time';
  }

  Future<String> _setTimer(RegExpMatch m) async {
    final length = parseDuration(m[1]!);
    if (length == Duration.zero || length > const Duration(hours: 24)) {
      return 'Der Timer geht von einer Sekunde bis 24 Stunden';
    }
    await phone.setTimer(length);
    return 'Timer läuft: ${m[1]}';
  }

  static String _unclear(String spoken, List<Contact> found) => found.isEmpty
      ? 'Kein Kontakt gefunden: $spoken'
      : 'Nicht eindeutig: ${found.map((c) => c.name).join(', ')}';
}

/// Genauer Name vor Teilen davon. Pro Name nur die erste Nummer.
List<Contact> findContact(List<Contact> contacts, String spoken) {
  Set<String> words(String s) => s
      .toLowerCase()
      .split(RegExp(r'[\s-]+'))
      .where((w) => w.isNotEmpty)
      .toSet();
  final byName = <String, Contact>{};
  for (final contact in contacts) {
    byName.putIfAbsent(contact.name.toLowerCase(), () => contact);
  }
  if (byName[spoken.toLowerCase()] case final exact?) return [exact];
  final wanted = words(spoken);
  if (wanted.isEmpty) return [];
  return [
    for (final contact in byName.values)
      if (words(contact.name).containsAll(wanted)) contact,
  ];
}

/// Für wa.me: nur Ziffern mit Landesvorwahl, ohne Vorwahl gilt Österreich.
String internationalNumber(String number) {
  final digits = number.replaceAll(RegExp(r'\D'), '');
  if (number.trimLeft().startsWith('+')) return digits;
  if (digits.startsWith('00')) return digits.substring(2);
  return digits.startsWith('0') ? '43${digits.substring(1)}' : digits;
}
