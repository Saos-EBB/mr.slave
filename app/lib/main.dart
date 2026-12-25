import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'kernel/actions.dart';
import 'kernel/database.dart';
import 'kernel/export.dart';
import 'kernel/plugin/plugin_host.dart';
import 'kernel/reminders.dart';
import 'kernel/seed.dart';
import 'kernel/ui/app.dart';
import 'plugins/training/training_plugin.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = await openAppDatabase();
  final actions = EntryActions(db);
  await actions.seed(
    parseSeed(await rootBundle.loadString('assets/seed.json')),
  );
  final plugins = await PluginHost.start(db, actions, [TrainingPlugin()]);
  final reminders = await Reminders.start(actions);
  actions.addListener(reminders.sync);
  unawaited(reminders.sync());
  runApp(
    MiniclawApp(
      actions: actions,
      plugins: plugins,
      onExport: () => exportDatabase(db),
    ),
  );
}
