import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'laptop/job.dart';

/// Ein Auftrag am Laptop ist fertig.
Future<void> showJobNotice(Job job) => showNotice(
  tag: 'claude-${job.id}',
  title: job.command == null
      ? 'Claude ${job.state.label}: ${job.project}'
      : '${job.command} ${job.state.label}',
  body: job.result,
);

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
