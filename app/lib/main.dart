import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'kernel/actions.dart';
import 'kernel/database.dart';
import 'kernel/export.dart';
import 'kernel/home_screen.dart';
import 'kernel/plugin/plugin_host.dart';
import 'kernel/reminders.dart';
import 'kernel/todo_inbox.dart';
import 'kernel/ui/app.dart';
import 'kernel/voice/talk_key.dart';
import 'kernel/voice/voice_commands.dart';
import 'kernel/voice/voice_controller.dart';
import 'plugins/phone/phone_plugin.dart';
import 'plugins/training/training_plugin.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = await openAppDatabase();
  final actions = EntryActions(db);
  final plugins = await PluginHost.start(db, actions, [
    TrainingPlugin(),
    PhonePlugin(),
  ]);
  final voice = VoiceController(VoiceCommands(actions, plugins));
  unawaited(voice.load());
  final reminders = await Reminders.start(actions);
  actions.addListener(reminders.sync);
  unawaited(reminders.sync());
  final todoInbox = await TodoInbox.load();
  runApp(
    MiniclawApp(
      actions: actions,
      plugins: plugins,
      voice: voice,
      todoInbox: todoInbox,
      onExport: () => exportDatabase(db),
      onAddWidget: addToHomeScreen,
      onOpenPlan: openPlanFile,
      takeTalkKey: takeTalkKey,
    ),
  );
}
