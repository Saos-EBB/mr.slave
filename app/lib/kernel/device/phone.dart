import 'package:flutter/services.dart';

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

typedef Contact = ({String name, String number});

/// Was Android für die Sprachbefehle macht (`PhoneChannel.kt`).
class Phone {
  const Phone();

  static const _channel = MethodChannel('miniclaw/phone');

  /// Fragt beim ersten Mal nach dem Zugriff. Die Kontakte bleiben am Handy.
  Future<List<Contact>> contacts() async => [
    for (final row in (await _channel.invokeListMethod<Map<Object?, Object?>>(
      'contacts',
    ))!)
      (name: row['name']! as String, number: row['number']! as String),
  ];

  /// Chats und Mails vom letzten Tag, älteste zuerst. `null`, solange der Zugriff
  /// auf Benachrichtigungen fehlt. Android öffnet dann die Einstellung.
  Future<List<PhoneMessage>?> messages() async {
    final rows = await _channel.invokeListMethod<Map<Object?, Object?>>(
      'messages',
    );
    return rows == null
        ? null
        : [
            for (final row in rows)
              (
                app: MessageApp.values.firstWhere(
                  (app) => app.package == row['app'],
                ),
                sender: row['sender']! as String,
                text: row['text']! as String,
                time: DateTime.fromMillisecondsSinceEpoch(row['time']! as int),
                isNew: row['new']! as bool,
              ),
          ];
  }

  /// Zugriff auf Dateien. Fragt beim ersten Mal, wirft bei Nein.
  Future<void> allowStorage() => _channel.invokeMethod('allowStorage');

  Future<void> openUrl(Uri url, {String? app}) =>
      _channel.invokeMethod('openUrl', {'url': '$url', 'app': app});

  Future<void> openApp(String app) =>
      _channel.invokeMethod('openApp', {'app': app});

  /// Sucht [query] in [app] und spielt den ersten Treffer.
  Future<void> playSearch(String app, String query) =>
      _channel.invokeMethod('playSearch', {'app': app, 'query': query});

  /// Geht an die App, die zuletzt Musik gespielt hat.
  Future<void> pressMediaKey(MediaKey key) =>
      _channel.invokeMethod('mediaKey', {'code': key.code});

  /// Öffnet das Telefon mit der Nummer. Den Anruf startet der Mensch.
  Future<void> dial(String number) =>
      _channel.invokeMethod('dial', {'number': number});

  Future<void> setAlarm(int hour, int minute) =>
      _channel.invokeMethod('setAlarm', {'hour': hour, 'minute': minute});

  Future<void> setTimer(Duration length) =>
      _channel.invokeMethod('setTimer', {'seconds': length.inSeconds});
}
