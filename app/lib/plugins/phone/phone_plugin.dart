import 'package:timezone/timezone.dart' as tz;

import '../../kernel/day.dart';
import '../../kernel/device/contacts.dart';
import '../../kernel/device/phone.dart';
import '../../kernel/device/phone_command.dart';
import '../../kernel/partner.dart';
import '../../kernel/plugin/plugin.dart';
import '../../kernel/remote/confirm_page.dart';
import '../../kernel/voice/parser.dart';
import '../../kernel/voice/synonyms.dart';
import 'phone_actions.dart';

/// Anrufen, öffnen, suchen, Wecker und Timer.
class PhonePlugin extends MiniclawPlugin {
  PhonePlugin({
    required this.partner,
    this.phone = const Phone(),
    this.now = _now,
  });

  final Partner partner;
  final Phone phone;
  late final _contacts = Contacts(phone, partner);
  final tz.TZDateTime Function() now;

  static tz.TZDateTime _now() => tz.TZDateTime.now(vienna);

  static const _whatsApp = 'com.whatsapp';
  static const _browser = 'com.brave.browser';

  /// Was Whisper aus "Timer" macht. Zählt nur, wenn sonst nichts im Satz steht.
  static const _misheardTimer =
      'teimer?|taimer?|teimen?|time[nrs]?|timing|teilen?|teiler|keimen?|keine|'
      'keiner|theme|thema|team|daimler|tamer';

  @override
  String get id => 'phone';

  @override
  String get name => 'Handy';

  @override
  List<SpokenAction> get spokenActions => phoneActions;

  @override
  List<VoicePattern> get voicePatterns => [
    // Whisper schreibt "ruf" auch als "ruft" oder klebt den Namen dran.
    phonePageCommand(
      r'^(?:bitte )?ruf(?:[et]? |-)?(?:(?:bitte|mal|jetzt),? )*(.+?) an$',
      _call,
    ),
    phonePageCommand(
      r'^(?:(?:kannst du|ich (?:will|möchte|muss)|bitte|jetzt) )*'
      r'(.+?) (?:bitte )?anrufen$',
      _callIfKnown,
      unlessEntry: true,
    ),
    phonePageCommand(r'^(?:anruf|telefonat) (?:bei|an|mit) (.+)$', _call),
    for (final (pattern, app, name) in const [
      ('whats ?app', _whatsApp, 'WhatsApp'),
      ('browser|brave|internet', _browser, 'Der Browser'),
    ])
      phoneCommand('^(?:(?:öffne|starte) (?:den |das )?(?:$pattern)'
          '|mach (?:den |das )?(?:$pattern) auf)\$', (_) async {
        await phone.openApp(app);
        return '$name ist offen';
      }),
    phoneCommand(r'^(?:öffne|geh auf|zeig(?: mir)?) (?:https?://)?'
        r'((?:[a-z0-9äöüß-]+\.)+[a-z]{2,})(?: im browser)?$', (m) async {
      await phone.openUrl(Uri.https(m[1]!.toLowerCase()));
      return '${m[1]} ist offen';
    }),
    phoneCommand(r'^(?:suche?|google|googel) (?:bitte )?'
        r'(?:im (?:browser|internet|netz) )?(?:nach )?(.+)$', (m) async {
      await phone.openUrl(
        Uri.https('search.brave.com', '/search', {'q': m[1]}),
      );
      return 'Suche nach ${m[1]}';
    }),
    phoneCommand(
      '^(?:weckt? mich|(?:stelle? |mach |setze? )?(?:mir )?(?:bitte )?'
      '(?:einen |den )?(?:wecker|alarm)(?: stellen)?)'
      '(?: (?:auf|für))?(?: (morgen)(?: früh)?)?(?: (?:um|auf))? '
      '(halb )?($numberPattern)(?:[:.](\\d{2}))?(?: uhr(?: (\\d{1,2}))?)?'
      r'(?: stellen)?$',
      _setAlarm,
    ),
    phoneCommand(
      '^(?=.*(?<![\\wäöüß])timer(?![\\wäöüß])).*?($durationPattern)',
      _setTimer,
    ),
    phoneCommand(
      '^(?:(?:stelle?|mach|starte|setze?) (?:mir )?(?:bitte )?(?:einen )?)?'
      '(?:(?:$_misheardTimer) )?(?:auf |für |von |in )?($durationPattern)'
      '(?:[ -](?:$_misheardTimer))?(?: stellen)?\$',
      _setTimer,
    ),
  ];

  Future<VoiceReply> _call(RegExpMatch m) async {
    final found = await _contacts.find(m[1]!);
    if (found.length != 1) return VoiceReply(Contacts.unclear(m[1]!, found));
    final name = _contacts.spokenName(found.single.name);
    if (phone.direct case final link?) {
      return VoiceReply(
        '$name anrufen?',
        page: ConfirmPage.call(
          link: link,
          name: found.single.name,
          number: found.single.number,
        ),
      );
    }
    await phone.dial(found.single.number);
    return VoiceReply('$name, zum Anrufen auf Grün tippen');
  }

  /// Ohne passenden Kontakt ist "Zahnarzt anrufen" kein Anruf.
  Future<VoiceReply?> _callIfKnown(RegExpMatch m) async {
    return (await _contacts.find(m[1]!)).isEmpty ? null : _call(m);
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
}
