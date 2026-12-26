import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:timezone/timezone.dart' as tz;

import 'day.dart';
import 'entry.dart';
import 'voice/parser.dart';

/// Wer per WhatsApp mit "./todo ..." auf die Liste schreiben darf. Die
/// Nachrichten fängt `WhatsAppListener.kt` ab, auch wenn die App zu ist.
class TodoInbox {
  TodoInbox(this.sender);

  static const source = 'whatsapp';

  /// Liest auch `WhatsAppListener.kt`.
  static const _senderKey = 'todoSender';
  static const _channel = MethodChannel('miniclaw/phone');

  /// Name wie in WhatsApp, leer heißt aus.
  String sender;

  static Future<TodoInbox> load() async =>
      TodoInbox(await HomeWidget.getWidgetData<String>(_senderKey) ?? '');

  /// `false`, solange der Zugriff auf Benachrichtigungen fehlt. Android öffnet
  /// dann die Einstellung.
  Future<bool> save(String name) async {
    sender = name.trim();
    await HomeWidget.saveWidgetData(_senderKey, sender);
    if (sender.isEmpty) return true;
    return (await _channel.invokeMethod<bool>('allowNotifications'))!;
  }
}

/// Anders als bei der Sprache geht nichts verloren: Was nicht als Zeitangabe
/// verstanden wird, steht wörtlich bei heute.
Entry parseTodo(String text, tz.TZDateTime now) {
  final entry = parseEntry(text, now);
  return Entry(
    title: entry?.title ?? cleanSpoken(text),
    tag: 'WhatsApp',
    date: entry == null ? Day.fromDate(now) : entry.date,
    weekdays: entry?.weekdays ?? const {},
    time: entry?.time,
    slot: entry?.slot,
    remindMin: entry?.remindMin,
  );
}
