import 'package:timezone/timezone.dart' as tz;

import '../../kernel/day.dart';
import '../../kernel/device/contacts.dart';
import '../../kernel/device/phone.dart';
import 'voice_notes.dart';

/// Was mit "meine Mails" oder "die letzte Nachricht von Mama" gemeint ist.
class MessageFilter {
  MessageFilter._(
    this.apps,
    this.sender, {
    required this.onlyLast,
    required this.onlyVoice,
  });

  /// `null`, wenn es nicht um Nachrichten geht. [mails]: "Nachrichten" ohne App
  /// meint auch Mails.
  static MessageFilter? parse(String wanted, {required bool mails}) {
    bool mentions(String pattern) =>
        RegExp(pattern, caseSensitive: false).hasMatch(wanted);
    final named = {
      if (mentions(r'mail|\bpost\b')) MessageApp.gmail,
      if (mentions('whats ?app|chat')) MessageApp.whatsApp,
      if (mentions('telegram|chat')) MessageApp.telegram,
      if (mentions(r'\bsms\b|chat')) MessageApp.sms,
    };
    if (named.isEmpty &&
        !mentions(r'nachricht|voice|\balles\b|\bneue[sn]?\b|\bwichtig')) {
      return null;
    }
    return MessageFilter._(
      named.isNotEmpty
          ? named
          : {
              for (final app in MessageApp.values)
                if (mails || app != MessageApp.gmail) app,
            },
      RegExp(
        r'\b(?:von|mit) (.+)$',
        caseSensitive: false,
      ).firstMatch(wanted)?[1],
      onlyVoice: mentions('sprach|voice'),
      onlyLast: mentions(r'\bletzten? (?!24|tag)'),
    );
  }

  final Set<MessageApp> apps;
  final String? sender;
  final bool onlyLast;
  final bool onlyVoice;

  /// Die neuen, oder alle vom letzten Tag, wenn nichts neu ist.
  ({List<PhoneMessage> messages, bool areNew}) select(
    List<PhoneMessage> all,
    Contacts contacts,
  ) {
    final found = [
      for (final message in all)
        if (apps.contains(message.app) &&
            (!onlyVoice || VoiceNotes.isVoice(message)))
          if (sender == null || contacts.isNamed(message.sender, sender!))
            message,
    ];
    if (onlyLast) {
      return (messages: found.reversed.take(1).toList(), areNew: true);
    }
    final fresh = [
      for (final message in found)
        if (message.isNew) message,
    ];
    return fresh.isEmpty
        ? (messages: found, areNew: false)
        : (messages: fresh, areNew: true);
  }
}

/// Längere Nachrichten werden für das Modell gekürzt.
const _maxMessage = 600;

/// "WhatsApp 25.12. 21:00, Schatz: Kommst du?"
String messageLine(PhoneMessage message, Contacts contacts) {
  String two(int n) => '$n'.padLeft(2, '0');
  final at = tz.TZDateTime.from(message.time, vienna);
  final text = message.text.replaceAll(RegExp(r'\s+'), ' ').trim();
  final short = text.length <= _maxMessage
      ? text
      : '${text.substring(0, _maxMessage)} ...';
  return '${message.app.label} ${at.day}.${at.month}. '
      '${two(at.hour)}:${two(at.minute)}, '
      '${contacts.spokenName(message.sender)}: $short';
}
