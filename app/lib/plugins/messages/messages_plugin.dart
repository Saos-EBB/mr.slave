import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';

import '../../kernel/device/contacts.dart';
import '../../kernel/device/phone.dart';
import '../../kernel/device/phone_command.dart';
import '../../kernel/partner.dart';
import '../../kernel/plugin/plugin.dart';
import '../../kernel/voice/synonyms.dart';
import 'inbox.dart';
import 'messages_actions.dart';
import 'voice_notes.dart';

/// WhatsApp schreiben und vorlesen, neue Chats und Mails zusammenfassen.
class MessagesPlugin extends MiniclawPlugin {
  MessagesPlugin({
    required this.partner,
    required Future<String> Function(Uint8List audio) transcribe,
    this.phone = const Phone(),
    Directory? voiceNotes,
  }) : _voiceNotes = VoiceNotes(
         phone: phone,
         transcribe: transcribe,
         root: voiceNotes,
       );

  final Partner partner;
  final Phone phone;
  final VoiceNotes _voiceNotes;
  late final _contacts = Contacts(phone, partner);

  static const _whatsApp = 'com.whatsapp';

  /// Etwa eine Minute Vorlesen.
  static const _maxSpoken = 900;

  /// Eine lange Sprachnachricht soll ganz drankommen.
  static const _maxSpokenVoice = 3000;

  /// Zeichen für das Modell. Es liest höchstens 4096 Wortteile auf einmal.
  static const _maxSummarized = 7000;

  /// So viele schon gesehene Nachrichten liest miniclaw vor.
  static const _maxSeen = 3;
  static const _nothing = 'In den letzten 24 Stunden ist dazu nichts gekommen';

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
      r'^(?:lies|liest|lese|les|zeig)(?: mir)?(?:,? (?:bitte|mal))* '
      r'(.+?)(?: vor)?$',
      _readMessages,
      aloud: true,
    ),
    phoneCommand(
      r'^(?:was )?hat (?:mir )?(.+?) (?:mir )?geschrieben$',
      _readFrom,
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

  Future<String?> _readMessages(RegExpMatch m) async {
    final filter = MessageFilter.parse(m[1]!, mails: false);
    return filter == null ? null : _read(filter);
  }

  /// "Was hat Mama geschrieben?" "Was hat Goethe geschrieben?" geht an die KI.
  Future<String?> _readFrom(RegExpMatch m) async {
    final all = await phone.messages();
    final known =
        all?.any((message) => _contacts.isNamed(message.sender, m[1]!)) ??
        false;
    if (!known && (await _contacts.find(m[1]!)).isEmpty) return null;
    return _read(MessageFilter.parse('Nachrichten von ${m[1]}', mails: true)!);
  }

  Future<String> _read(MessageFilter filter) async {
    final all = await phone.messages();
    if (all == null) return _allowFirst;
    final (:messages, :areNew) = filter.select(all, _contacts);
    if (messages.isEmpty) return _nothing;
    // Schon Gesehenes nur kurz: die letzten paar.
    final chosen = areNew
        ? messages
        : messages.skip(max(0, messages.length - _maxSeen)).toList();
    final spoken = await _voiceNotes.writeOut(chosen, all);
    final limit = chosen.any(VoiceNotes.isVoice) ? _maxSpokenVoice : _maxSpoken;
    final text = [
      if (!areNew) 'Nichts Neues. Zuletzt:',
      for (final message in spoken)
        '${_contacts.spokenName(message.sender)}: ${_sentence(message.text)}',
    ].join(' ');
    return text.length <= limit
        ? text
        : '${text.substring(0, limit)} und so weiter';
  }

  static String _sentence(String text) =>
      RegExp(r'[.!?]$').hasMatch(text) ? text : '$text.';

  /// "alles", "meine Mails", "die Chats von Mama".
  Future<VoiceReply?> _summarize(RegExpMatch m, PluginContext context) async {
    final filter = MessageFilter.parse(m[1]!, mails: true);
    if (filter == null) return null;
    final List<PhoneMessage>? all;
    try {
      all = await phone.messages();
    } on PlatformException catch (e) {
      return VoiceReply(e.message ?? 'Das hat nicht geklappt');
    }
    if (all == null) return VoiceReply(_allowFirst);
    final (:messages, :areNew) = filter.select(all, _contacts);
    if (messages.isEmpty) return VoiceReply(_nothing);
    final lines = [
      for (final m in await _voiceNotes.writeOut(messages, all))
        messageLine(m, _contacts),
    ];
    // Die neuesten zählen, wenn nicht alle hineinpassen.
    var start = lines.length;
    for (var length = 0; start > 0; start--) {
      length += lines[start - 1].length + 1;
      if (length > _maxSummarized) break;
    }
    final text = lines.skip(start).join('\n');
    final ai = context.ai;
    if (ai == null) return VoiceReply('Die KI am Laptop ist nicht verbunden');
    return VoiceReply(
      [
        if (!areNew) 'Nichts Neues. Aus den letzten 24 Stunden:',
        await ai.summarize(text),
        if (start > 0) '$start ältere fehlen.',
      ].join(' '),
      details: text,
    );
  }
}
