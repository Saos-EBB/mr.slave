import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'kernel/actions.dart';
import 'kernel/database.dart';
import 'kernel/export.dart';
import 'kernel/home_screen.dart';
import 'kernel/plugin/plugin_host.dart';
import 'kernel/reminders.dart';
import 'kernel/partner.dart';
import 'kernel/ui/app.dart';
import 'kernel/voice/synonyms.dart';
import 'kernel/voice/talk_key.dart';
import 'kernel/voice/voice_commands.dart';
import 'kernel/voice/voice_controller.dart';
import 'plugins/glossary/glossary.dart';
import 'plugins/glossary/glossary_plugin.dart';
import 'plugins/messages/messages_plugin.dart';
import 'plugins/music/music_plugin.dart';
import 'plugins/phone/phone_plugin.dart';
import 'plugins/training/training_plugin.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = await openAppDatabase();
  final actions = EntryActions(db);
  final partner = await Partner.load();
  final plugins = await PluginHost.start(db, actions, [
    TrainingPlugin(),
    // Nachrichten zuerst: In einer Nachricht darf "Timer" vorkommen.
    MessagesPlugin(partner: partner),
    MusicPlugin(),
    PhonePlugin(partner: partner),
    GlossaryPlugin(await Glossary.load()),
  ]);
  final voice = VoiceController(
    VoiceCommands(actions, plugins, synonyms: await Synonyms.load()),
  );
  unawaited(voice.load());
  final reminders = await Reminders.start(actions);
  actions.addListener(reminders.sync);
  unawaited(reminders.sync());
  runApp(
    MiniclawApp(
      actions: actions,
      plugins: plugins,
      voice: voice,
      partner: partner,
      onExport: () => exportDatabase(db),
      onAddWidget: addToHomeScreen,
      onOpenPlan: openPlanFile,
      takeTalkKey: takeTalkKey,
    ),
  );
}
