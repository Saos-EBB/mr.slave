import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';

import '../../kernel/device/contacts.dart';
import '../../kernel/device/phone.dart';
import '../../kernel/device/phone_command.dart';
import '../../kernel/partner.dart';
import '../../kernel/plugin/plugin.dart';
import '../../kernel/remote/confirm_page.dart';
import '../../kernel/voice/synonyms.dart';
import '../../kernel/voice/voice.dart';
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
    VoiceNotes? notes,
  }) : _voiceNotes =
           notes ??
           VoiceNotes(phone: phone, transcribe: transcribe, root: voiceNotes);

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
  static const _maxMails = 8;
  static const _maxSubject = 80;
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
    phonePageCommand(
      r'^(?:schreibe?|schicke?),? (?:bitte )?(?:eine )?'
      r'(?:(?:whats ?app|nachricht)(?:[- ]nachricht)? )?(?:an )?(.+)$',
      _writeMessage,
    ),
  ];

  Future<VoiceReply?> _writeMessage(RegExpMatch m) async {
    final contacts = await phone.contacts();
    final words = m[1]!.split(' ');
    // Der Name kann mehrere Wörter haben, der längste Treffer gilt.
    for (var n = words.length < 4 ? words.length : 4; n > 0; n--) {
      final name = words.take(n).join(' ').replaceFirst(RegExp(r'[,:]$'), '');
      final found = _contacts.findIn(contacts, name);
      if (found.isEmpty) continue;
      if (found.length > 1) return VoiceReply(Contacts.unclear(name, found));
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
      final message = text.isEmpty
          ? ''
          : text[0].toUpperCase() + text.substring(1);
      final number = internationalNumber(found.single.number);
      final reply =
          'Nachricht an ${_contacts.spokenName(found.single.name)}, bitte prüfen und senden';
      if (phone.direct case final link?) {
        return VoiceReply(
          reply,
          page: ConfirmPage.message(
            link: link,
            name: found.single.name,
            number: number,
            text: message,
          ),
        );
      }
      await phone.openUrl(
        Uri.https('wa.me', '/$number', {
          if (message.isNotEmpty) 'text': message,
        }),
        app: _whatsApp,
      );
      return VoiceReply(reply);
    }
    // "Schreib Bewerbung morgen um 8" ist ein Eintrag, keine Nachricht.
    final meant = RegExp('whats ?app|nachricht', caseSensitive: false);
    return meant.hasMatch(m[0]!)
        ? VoiceReply('Kein Kontakt gefunden: ${words.first}')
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
    final (:text, :skipped) = _fitting(lines);
    final ai = context.ai;
    if (ai == null) return VoiceReply('Die KI am Laptop ist nicht verbunden');
    return VoiceReply(
      [
        if (!areNew) 'Nichts Neues. Aus den letzten 24 Stunden:',
        await ai.summarize(text),
        if (skipped > 0) '$skipped ältere fehlen.',
      ].join(' '),
      details: text,
    );
  }

  /// Die neuesten zählen, wenn nicht alle hineinpassen.
  static ({String text, int skipped}) _fitting(List<String> lines) {
    var start = lines.length;
    for (var length = 0; start > 0; start--) {
      length += lines[start - 1].length + 1;
      if (length > _maxSummarized) break;
    }
    return (text: lines.skip(start).join('\n'), skipped: start);
  }

  @override
  Future<List<ReportPart>> report(PluginContext context) async {
    List<ReportPart> only(String line) => [
      (title: 'Nachrichten', lines: [line], details: null),
    ];
    final List<PhoneMessage> all;
    try {
      final known = await phone.messages();
      if (known == null) return only(_allowFirst);
      all = await _voiceNotes.writeOut(known, known);
    } on PlatformException catch (e) {
      return only(e.message ?? 'Nicht lesbar');
    }
    final fresh = [
      for (final m in all)
        if (m.isNew) m,
    ];
    String lines(Iterable<PhoneMessage> messages) =>
        _fitting([for (final m in messages) messageLine(m, _contacts)]).text;
    final chats = lines(fresh.where((m) => m.app != MessageApp.gmail));
    final mails = [
      for (final m in fresh.reversed)
        if (m.app == MessageApp.gmail) '${m.sender}: ${_subject(m.text)}',
    ];
    final everything = lines(all);
    final ai = context.ai;
    Future<List<String>> think(Future<List<String>> Function() ask) async {
      try {
        return await ask();
      } on VoiceException catch (e) {
        return [e.message];
      }
    }

    const offline = 'Die KI am Laptop ist nicht verbunden';
    return [
      (
        title: 'Zu tun aus Nachrichten',
        lines: everything.isEmpty
            ? const ['Nichts']
            : ai == null
            ? const [offline]
            : await think(() async {
                final tasks = await ai.findTasks(everything);
                return tasks.isEmpty ? const ['Nichts'] : tasks;
              }),
        details: null,
      ),
      (
        title: 'Neue Chats',
        lines: chats.isEmpty
            ? const ['Keine']
            : ai == null
            ? const [offline]
            : await think(() async => [await ai.summarize(chats)]),
        details: null,
      ),
      (
        title: 'Neue Mails',
        lines: mails.isEmpty
            ? const ['Keine']
            : [
                ...mails.take(_maxMails),
                if (mails.length > _maxMails)
                  'und ${mails.length - _maxMails} weitere',
              ],
        details: everything.isEmpty ? null : everything,
      ),
    ];
  }

  /// Gmail schreibt den Betreff in die erste Zeile.
  static String _subject(String text) {
    final line = text.trim().split('\n').first.trim();
    return line.length <= _maxSubject
        ? line
        : '${line.substring(0, _maxSubject)} ...';
  }
}
