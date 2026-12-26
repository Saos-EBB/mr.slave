import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Meldung eines Moduls. Dieselbe [tag] ersetzt die ältere. Erst nach
/// `Reminders.start` aufrufen, das richtet die Benachrichtigungen ein.
Future<void> showNotice({
  required String tag,
  required String title,
  required String body,
}) => FlutterLocalNotificationsPlugin().show(
  id: 0,
  title: title,
  body: body,
  notificationDetails: NotificationDetails(
    android: AndroidNotificationDetails(
      'notices',
      'Meldungen',
      tag: tag,
      importance: Importance.high,
      priority: Priority.high,
      styleInformation: BigTextStyleInformation(body),
    ),
  ),
);
