import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    hide Day;
import 'package:home_widget/home_widget.dart';
import 'package:timezone/timezone.dart' as tz;

import 'actions.dart';
import 'database.dart';
import 'day.dart';
import 'home_screen.dart';
import 'reminder_plan.dart';
import 'todo_inbox.dart';

const _doneAction = 'done';
const _snoozeAction = 'snooze';
const _snoozeTime = Duration(minutes: 10);
const _channel = 'reminders';
const _reloadPort = 'miniclaw/reload';

const _details = NotificationDetails(
  android: AndroidNotificationDetails(
    _channel,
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

/// Hält Benachrichtigungen und Widget auf dem Stand der Einträge. Nach einem
/// Neustart des Handys plant das Paket die Erinnerungen selbst wieder ein.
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
    await HomeWidget.registerInteractivityCallback(onBackgroundUri);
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
    await updateHomeScreen(_actions);
    final plan = await planReminders(_actions, tz.TZDateTime.now(vienna));
    final pending = {
      for (final p in await _plugin.pendingNotificationRequests())
        p.id: p.payload!,
    };
    final (:cancel, :schedule) = reconcile(plan, pending);
    for (final active in await _plugin.getActiveNotifications()) {
      final id = active.id;
      // Meldungen der Module bleiben stehen.
      if (active.channelId != _channel) continue;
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

/// Knöpfe der Benachrichtigung.
@pragma('vm:entry-point')
Future<void> onReminderAction(NotificationResponse response) =>
    _inBackground((actions, reminders) async {
      final reminder = Reminder.fromPayload(response.payload!);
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
    });

/// Haken im Widget oder "./todo" aus WhatsApp.
@pragma('vm:entry-point')
Future<void> onBackgroundUri(Uri? uri) => _inBackground((actions, _) async {
  switch (uri!) {
    case Uri(
      host: 'done',
      queryParameters: {'entry': final id, 'day': final day},
    ):
      await actions.completeEntry(id, Day.parse(day), source: 'tipp');
    case Uri(host: 'todo', queryParameters: {'text': final text}):
      await actions.createEntry(
        parseTodo(text, tz.TZDateTime.now(vienna)),
        source: todoSource,
      );
  }
});

/// Android startet für Knöpfe außerhalb der App einen eigenen Isolate, auch
/// wenn die App zu ist.
Future<void> _inBackground(
  Future<void> Function(EntryActions actions, Reminders reminders) action,
) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  final actions = EntryActions(await openAppDatabase());
  final reminders = await Reminders._create(actions);
  await action(actions, reminders);
  await reminders.sync();
  IsolateNameServer.lookupPortByName(_reloadPort)?.send(null);
}
