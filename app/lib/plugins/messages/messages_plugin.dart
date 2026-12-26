import 'package:flutter/services.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../kernel/day.dart';
import '../../kernel/device/contacts.dart';
import '../../kernel/device/phone.dart';
import '../../kernel/device/phone_command.dart';
import '../../kernel/partner.dart';
import '../../kernel/plugin/plugin.dart';
import '../../kernel/voice/synonyms.dart';
import 'messages_actions.dart';

/// WhatsApp schreiben und vorlesen, neue Chats und Mails zusammenfassen.
class MessagesPlugin extends MiniclawPlugin {
  MessagesPlugin({required this.partner, this.phone = const Phone()});

  final Partner partner;
  final Phone phone;
  late final _contacts = Contacts(phone, partner);

  static const _whatsApp = 'com.whatsapp';

  /// Etwa eine Minute Vorlesen.
  static const _maxSpoken = 900;

  /// Zeichen für das Modell. Es liest höchstens 4096 Wortteile auf einmal.
  static const _maxSummarized = 7000;
  static const _maxMessage = 600;

  static const _allowFirst =
      'Bitte miniclaw in dieser Liste einschalten, dann nochmal fragen';

  @override
  String get id => 'messages';

  @override
  String get name => 'Nachrichten';

  @override
  List<SpokenAction> get spokenActions => messagesActions;

  @override
  List<VoicePattern> get voicePatterns => [
    phoneCommand(
      r'^(?:lies|lese|les)(?: mir)?(?: bitte)?(?: meine| die)?(?: neuen?)? '
      r'(?:whats ?app|nachrichten)(?:[- ]?nachrichten)?(?: vor)?$',
      _readMessages,
      aloud: true,
    ),
    VoicePattern(
      RegExp(r'^fass[et]? (.+) zusammen$', caseSensitive: false),
      _summarize,
    ),
    phoneCommand(
      r'^(?:schreibe?|schicke?),? (?:bitte )?(?:eine )?'
      r'(?:(?:whats ?app|nachricht)(?:[- ]nachricht)? )?(?:an )?(.+)$',
      _writeMessage,
    ),
  ];

  Future<String?> _writeMessage(RegExpMatch m) async {
    final contacts = await phone.contacts();
    final words = m[1]!.split(' ');
    // Der Name kann mehrere Wörter haben, der längste Treffer gilt.
    for (var n = words.length < 4 ? words.length : 4; n > 0; n--) {
      final name = words.take(n).join(' ').replaceFirst(RegExp(r'[,:]$'), '');
      final found = _contacts.findIn(contacts, name);
      if (found.isEmpty) continue;
      if (found.length > 1) return Contacts.unclear(name, found);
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
      return 'Nachricht an ${_contacts.spokenName(found.single.name)}, bitte prüfen und senden';
    }
    // "Schreib Bewerbung morgen um 8" ist ein Eintrag, keine Nachricht.
    final meant = RegExp('whats ?app|nachricht', caseSensitive: false);
    return meant.hasMatch(m[0]!)
        ? 'Kein Kontakt gefunden: ${words.first}'
        : null;
  }

  String _spokenMessage(String message) {
    final sender = message.split(': ').first;
    return _contacts.spokenName(sender) + message.substring(sender.length);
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
          if (sender == null || _contacts.isNamed(message.sender, sender))
            _line(message),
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

  String _line(PhoneMessage message) {
    String two(int n) => '$n'.padLeft(2, '0');
    final at = tz.TZDateTime.from(message.time, vienna);
    final text = message.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return '${message.app.label} ${at.day}.${at.month}. '
        '${two(at.hour)}:${two(at.minute)}, ${_contacts.spokenName(message.sender)}: '
        '${text.length <= _maxMessage ? text : '${text.substring(0, _maxMessage)} ...'}';
  }
}
