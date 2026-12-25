import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'actions.dart';
import 'database.dart';
import 'day.dart';
import 'reminder_plan.dart';

const _doneAction = 'done';
const _snoozeAction = 'snooze';
const _snoozeTime = Duration(minutes: 10);
const _reloadPort = 'miniclaw/reload';

const _details = NotificationDetails(
  android: AndroidNotificationDetails(
    'reminders',
    'Erinnerungen',
    importance: Importance.max,
    priority: Priority.high,
    category: AndroidNotificationCategory.reminder,
    actions: [
      AndroidNotificationAction(_doneAction, 'Erledigt'),
      AndroidNotificationAction(_snoozeAction, '10 min später'),
    ],
  ),
);

/// Hält die geplanten Benachrichtigungen auf dem Stand der Einträge. Nach einem
/// Neustart des Handys plant das Paket sie selbst wieder ein.
class Reminders {
  Reminders._(this._actions);

  final EntryActions _actions;
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _running;
  bool _again = false;

  /// Für die App: lädt neu, wenn im Hintergrund etwas abgehakt wurde.
  static Future<Reminders> start(EntryActions actions) async {
    final port = ReceivePort()..listen((_) => actions.reload());
    IsolateNameServer.removePortNameMapping(_reloadPort);
    IsolateNameServer.registerPortWithName(port.sendPort, _reloadPort);
    return _create(actions);
  }

  static Future<Reminders> _create(EntryActions actions) async {
    final reminders = Reminders._(actions);
    await reminders._plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
      ),
      onDidReceiveBackgroundNotificationResponse: onReminderAction,
    );
    return reminders;
  }

  /// Läuft nie doppelt. Kommt währenddessen eine Änderung, folgt noch ein Lauf.
  Future<void> sync() {
    _again = true;
    return _running ??= _syncLoop().whenComplete(() => _running = null);
  }

  Future<void> _syncLoop() async {
    while (_again) {
      _again = false;
      await _syncOnce();
    }
  }

  Future<void> _syncOnce() async {
    final plan = await planReminders(_actions, tz.TZDateTime.now(vienna));
    final pending = {
      for (final p in await _plugin.pendingNotificationRequests())
        p.id: p.payload!,
    };
    final (:cancel, :schedule) = reconcile(plan, pending);
    for (final active in await _plugin.getActiveNotifications()) {
      final id = active.id;
      if (id != null && !plan.openIds.contains(id)) cancel.add(id);
    }
    for (final id in cancel) {
      await _plugin.cancel(id: id);
    }
    for (final reminder in schedule) {
      await _schedule(reminder);
    }
  }

  Future<void> _schedule(Reminder r) => _plugin.zonedSchedule(
    id: r.id,
    title: r.title,
    body: r.body,
    payload: r.payload,
    scheduledDate: r.at,
    notificationDetails: _details,
    androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
  );
}

/// Knöpfe der Benachrichtigung. Android startet dafür einen eigenen Isolate,
/// auch wenn die App zu ist.
@pragma('vm:entry-point')
Future<void> onReminderAction(NotificationResponse response) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  final reminder = Reminder.fromPayload(response.payload!);
  final actions = EntryActions(await openAppDatabase());
  final reminders = await Reminders._create(actions);
  switch (response.actionId) {
    case _doneAction:
      await actions.completeEntry(
        reminder.entryId,
        reminder.day,
        source: 'tipp',
      );
    case _snoozeAction:
      await reminders._schedule(
        reminder.snoozeUntil(tz.TZDateTime.now(vienna).add(_snoozeTime)),
      );
  }
  await reminders.sync();
  IsolateNameServer.lookupPortByName(_reloadPort)?.send(null);
}
