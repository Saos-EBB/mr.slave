import 'package:flutter/services.dart';

import '../remote/desktop_link.dart';

/// Die Tasten einer Fernbedienung, mit den Codes von Android.
enum MediaKey {
  play(126),
  pause(127),
  next(87),
  previous(88);

  const MediaKey(this.code);
  final int code;
}

/// Apps, deren Benachrichtigungen miniclaw liest, wie in `WhatsAppListener.kt`.
enum MessageApp {
  whatsApp('com.whatsapp', 'WhatsApp'),
  telegram('org.telegram.messenger', 'Telegram'),
  sms('com.samsung.android.messaging', 'SMS'),
  gmail('com.google.android.gm', 'Mail');

  const MessageApp(this.package, this.label);
  final String package;
  final String label;
}

typedef PhoneMessage = ({
  MessageApp app,
  String sender,
  String text,
  DateTime time,

  /// Die Benachrichtigung steht noch da.
  bool isNew,
});

/// So kommt eine Nachricht aus Kotlin und vom Desktop.
PhoneMessage phoneMessageFromRow(Map<Object?, Object?> row) => (
  app: MessageApp.values.firstWhere((app) => app.package == row['app']),
  sender: row['sender']! as String,
  text: row['text']! as String,
  time: DateTime.fromMillisecondsSinceEpoch(row['time']! as int),
  isNew: row['new']! as bool,
);

Map<String, Object?> phoneMessageToRow(PhoneMessage m) => {
  'app': m.app.package,
  'sender': m.sender,
  'text': m.text,
  'time': m.time.millisecondsSinceEpoch,
  'new': m.isNew,
};

typedef Contact = ({String name, String number});

/// Was Android für die Sprachbefehle macht (`PhoneChannel.kt`).
class Phone {
  const Phone();

  static const _channel = MethodChannel('miniclaw/phone');

  /// Verbindung zum Handy, wenn miniclaw am Desktop läuft. Dann genügt das OK
  /// dort, am Handy selbst macht den letzten Tipp der Mensch.
  DesktopLink? get direct => null;

  Future<Object?> invoke(String method, [Map<String, Object?>? args]) =>
      _channel.invokeMethod<Object?>(method, args);

  Future<List<Map<Object?, Object?>>?> _rows(String method) async =>
      (await invoke(method) as List?)?.cast<Map<Object?, Object?>>();

  /// `false`, solange der Zugriff auf Benachrichtigungen fehlt. Android öffnet
  /// dann die Einstellung.
  Future<bool> allowNotifications() async =>
      (await invoke('allowNotifications'))! as bool;

  /// Fragt beim ersten Mal nach dem Zugriff. Die Kontakte bleiben am Handy.
  Future<List<Contact>> contacts() async => [
    for (final row in (await _rows('contacts'))!)
      (name: row['name']! as String, number: row['number']! as String),
  ];

  /// Chats und Mails vom letzten Tag, älteste zuerst. `null`, solange der Zugriff
  /// auf Benachrichtigungen fehlt. Android öffnet dann die Einstellung.
  Future<List<PhoneMessage>?> messages() async {
    final rows = await _rows('messages');
    return rows == null
        ? null
        : [for (final row in rows) phoneMessageFromRow(row)];
  }

  /// Zugriff auf Dateien. Fragt beim ersten Mal, wirft bei Nein.
  Future<void> allowStorage() => invoke('allowStorage');

  Future<void> openUrl(Uri url, {String? app}) =>
      invoke('openUrl', {'url': '$url', 'app': app});

  Future<void> openApp(String app) => invoke('openApp', {'app': app});

  /// Sucht [query] in [app] und spielt den ersten Treffer.
  Future<void> playSearch(String app, String query) =>
      invoke('playSearch', {'app': app, 'query': query});

  /// Geht an die App, die zuletzt Musik gespielt hat.
  Future<void> pressMediaKey(MediaKey key) =>
      invoke('mediaKey', {'code': key.code});

  /// Öffnet das Telefon mit der Nummer. Den Anruf startet der Mensch.
  Future<void> dial(String number) => invoke('dial', {'number': number});

  Future<void> setAlarm(int hour, int minute) =>
      invoke('setAlarm', {'hour': hour, 'minute': minute});

  Future<void> setTimer(Duration length) =>
      invoke('setTimer', {'seconds': length.inSeconds});
}
