import 'dart:async';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'kernel/actions.dart';
import 'kernel/database.dart';
import 'kernel/device/phone.dart';
import 'kernel/export.dart';
import 'kernel/home_screen.dart';
import 'kernel/isolates.dart';
import 'kernel/laptop/job_board.dart';
import 'kernel/notices.dart';
import 'kernel/partner.dart';
import 'kernel/plugin/plugin_db.dart';
import 'kernel/plugin/plugin_host.dart';
import 'kernel/reminders.dart';
import 'kernel/remote/entry_ops.dart';
import 'kernel/remote/phone_ops.dart';
import 'kernel/remote/receiver.dart';
import 'kernel/remote/snapshot.dart';
import 'kernel/store.dart';
import 'kernel/ui/app.dart';
import 'kernel/voice/laptop_voice.dart';
import 'kernel/voice/synonyms.dart';
import 'kernel/voice/talk_key.dart';
import 'kernel/voice/voice.dart';
import 'kernel/voice/voice_commands.dart';
import 'kernel/voice/voice_controller.dart';
import 'modules.dart';
import 'plugins/commands/commands.dart';
import 'plugins/glossary/glossary.dart';
import 'plugins/messages/remote_voice_notes.dart';
import 'plugins/messages/chat_feed.dart';
import 'plugins/messages/voice_notes.dart';
import 'plugins/training/training_plugin.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = await openAppDatabase();
  final actions = EntryActions(db);
  final partner = await Partner.load();
  final glossary = await Glossary.load();
  final synonyms = await Synonyms.load();
  late final VoiceController voice;
  final board = JobBoard(
    send: (method, path, [body]) => voice.send(method, path, body),
    onFinished: showJobNotice,
  );
  final commands = await LaptopCommands.load(board);
  late final PluginHost plugins;
  plugins = await PluginHost.start(
    db,
    actions,
    buildModules(
      phone: const Phone(),
      partner: partner,
      glossary: glossary,
      commands: commands,
      board: board,
      voice: () => voice,
      others: (ai) => plugins.report(ai),
    ),
  );
  voice = VoiceController(VoiceCommands(actions, plugins, synonyms: synonyms));
  unawaited(voice.load());
  final reminders = await Reminders.start(actions);
  actions.addListener(reminders.sync);
  actions.addListener(ChangePort.remote.notify);
  // Im Hintergrund abgehakt oder am Desktop geändert.
  ChangePort.app.listen(() async {
    await partner.reload();
    await glossary.reload();
    await synonyms.reload();
    actions.reload();
  });
  unawaited(reminders.sync());
  unawaited(board.load());
  unawaited(commands.refresh());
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

/// Empfängt Befehle vom Desktop. Startet `RemoteEngine.kt`, läuft auch ohne
/// offene App.
@pragma('vm:entry-point')
Future<void> remoteMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  final db = await openAppDatabase();
  final actions = EntryActions(db);
  final reminders = await Reminders.background(actions);
  const phone = Phone();

  LaptopVoice? laptop;
  Future<LaptopVoice> connect() async {
    if (laptop case final known?) return known;
    final saved = await VoiceController.savedLaptop(const SecureStore());
    if (saved == null) throw const VoiceException('Kein Voice-Server');
    return laptop = saved;
  }

  final notes = VoiceNotes(
    phone: phone,
    transcribe: (audio) async => (await connect()).transcribe(audio),
  );
  final feed = ChatFeed(
    phone: phone,
    notes: notes,
    send: (path, body) async =>
        (await connect()).send('POST', 'chats/$path', body),
  );
  const MethodChannel('miniclaw/messages')
      .setMethodCallHandler((_) async => feed.sync());
  final receiver = Receiver(
    onContact: feed.sync,
    send: (path, body) async {
      try {
        return await (await connect()).remote(path, body);
      } on VoiceException {
        // Adresse oder Token können sich geändert haben.
        laptop?.close();
        laptop = null;
        rethrow;
      }
    },
    change: (op, args) async {
      switch (op) {
        case 'setting':
          final key = args['key']! as String;
          if (!Store.shared.contains(key)) {
            throw StateError('Unbekannte Einstellung: $key');
          }
          await Store.instance.write(key, args['value']! as String);
        case 'insert' || 'remove':
          await PluginDb.replay(db, op, args);
        default:
          // Jedes Mal neu, weil Module in der App an- und ausgehen. Nur das
          // Training hört auf Ereignisse.
          await PluginHost.start(db, actions, [TrainingPlugin()]);
          await runEntryOp(actions, op, args);
          unawaited(reminders.sync());
      }
      ChangePort.app.notify();
    },
    act: (op, args, progress) => op == RemoteVoiceNotes.op
        ? RemoteVoiceNotes.answer(notes, args)
        : const PhoneOps(phone).run(op, args, progress),
    snapshot: () => readSnapshot(db, Store.instance),
    store: Store.instance,
  );
  ChangePort.remote.listen(receiver.push);
  await receiver.run();
}
