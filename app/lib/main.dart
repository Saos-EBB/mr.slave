import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'kernel/actions.dart';
import 'kernel/database.dart';
import 'kernel/export.dart';
import 'kernel/home_screen.dart';
import 'kernel/notices.dart';
import 'kernel/plugin/plugin_host.dart';
import 'kernel/reminders.dart';
import 'kernel/partner.dart';
import 'kernel/ui/app.dart';
import 'kernel/voice/synonyms.dart';
import 'kernel/voice/talk_key.dart';
import 'kernel/voice/voice_commands.dart';
import 'kernel/voice/voice_controller.dart';
import 'plugins/claude/claude_plugin.dart';
import 'plugins/claude/job_board.dart';
import 'plugins/glossary/glossary.dart';
import 'plugins/glossary/glossary_plugin.dart';
import 'plugins/messages/messages_plugin.dart';
import 'plugins/music/music_plugin.dart';
import 'plugins/phone/phone_plugin.dart';
import 'plugins/report/report_plugin.dart';
import 'plugins/training/training_plugin.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = await openAppDatabase();
  final actions = EntryActions(db);
  final partner = await Partner.load();
  late final VoiceController voice;
  final board = JobBoard(
    send: (method, path, [body]) => voice.send(method, path, body),
    onFinished: (job) => showNotice(
      tag: 'claude-${job.id}',
      title: 'Claude ${job.state.label}: ${job.project}',
      body: job.result,
    ),
  );
  late final PluginHost plugins;
  plugins = await PluginHost.start(db, actions, [
    ReportPlugin(others: (ai) => plugins.report(ai)),
    TrainingPlugin(),
    // Vor den Nachrichten, sonst wäre "Sag Claude ..." eine.
    ClaudePlugin(board),
    // Nachrichten zuerst: In einer Nachricht darf "Timer" vorkommen.
    MessagesPlugin(
      partner: partner,
      transcribe: (audio) => voice.transcribe(audio),
    ),
    MusicPlugin(),
    PhonePlugin(partner: partner),
    GlossaryPlugin(await Glossary.load()),
  ]);
  voice = VoiceController(
    VoiceCommands(actions, plugins, synonyms: await Synonyms.load()),
  );
  unawaited(voice.load());
  final reminders = await Reminders.start(actions);
  actions.addListener(reminders.sync);
  unawaited(reminders.sync());
  unawaited(board.load());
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
