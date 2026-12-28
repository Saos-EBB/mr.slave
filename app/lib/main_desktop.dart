import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    hide Day;
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'kernel/database.dart';
import 'kernel/day.dart';
import 'kernel/laptop/job_board.dart';
import 'kernel/notices.dart';
import 'kernel/partner.dart';
import 'kernel/plugin/plugin_host.dart';
import 'kernel/remote/desktop_link.dart';
import 'kernel/remote/entry_ops.dart';
import 'kernel/remote/remote_phone.dart';
import 'kernel/remote/snapshot.dart';
import 'kernel/store.dart';
import 'kernel/ui/app.dart';
import 'kernel/voice/desktop_audio.dart';
import 'kernel/voice/laptop_voice.dart';
import 'kernel/voice/synonyms.dart';
import 'kernel/voice/voice_commands.dart';
import 'kernel/voice/voice_controller.dart';
import 'modules.dart';
import 'plugins/chats/chat_board.dart';
import 'plugins/chats/chats_plugin.dart';
import 'plugins/commands/commands.dart';
import 'plugins/glossary/glossary.dart';
import 'plugins/messages/remote_voice_notes.dart';

/// miniclaw am Laptop. Der Stand gehört dem Handy, hier liegt ein Spiegel.
/// Adresse und Token kommen aus `scripts/desktop.sh`.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final env = Platform.environment;
  final url = env['MINICLAW_URL'];
  final token = env['MINICLAW_TOKEN'];
  if (url == null || token == null) {
    stderr.writeln('Bitte über scripts/desktop.sh starten');
    exit(1);
  }
  final data = env['XDG_DATA_HOME'] ?? '${env['HOME']}/.local/share';
  final folder = Directory('$data/miniclaw')..createSync(recursive: true);
  final store = FileStore(
    File('${folder.path}/settings.json'),
    fixed: {'voice.url': url, 'voice.token': token},
  );
  Store.instance = store;
  sqfliteFfiInit();
  final db = await openKernelDatabase(
    databaseFactoryFfi,
    '${folder.path}/miniclaw.db',
  );
  await FlutterLocalNotificationsPlugin().initialize(
    settings: const InitializationSettings(
      linux: LinuxInitializationSettings(defaultActionName: 'Öffnen'),
    ),
  );

  final laptop = LaptopVoice(url: Uri.parse(url), token: token);
  late final RemoteActions actions;
  late final Future<void> Function(Map<String, Object?> state) takeState;
  final link = DesktopLink(
    send: laptop.remote,
    outboxFile: File('${folder.path}/outbox.json'),
    onState: (state) => takeState(state),
  );
  store.onShared = (key, value) => unawaited(
    link.mirror('data.setting', {'key': key, 'value': value}, () async {}),
  );
  actions = RemoteActions(
    db,
    <T>(op, args, local) => link.mirror<T>('data.$op', args, local),
  );
  final phone = RemotePhone(link);
  final partner = await Partner.load(phone: phone);
  final glossary = await Glossary.load();
  final synonyms = await Synonyms.load();
  takeState = (state) async {
    await writeSnapshot(db, state);
    store.put((state['settings']! as Map).cast());
    await partner.reload();
    await glossary.reload();
    await synonyms.reload();
    actions.reload();
  };

  late final VoiceController voice;
  final board = JobBoard(
    send: (method, path, [body]) => voice.send(method, path, body),
    onFinished: showJobNotice,
  );
  final commands = await LaptopCommands.load(board);
  final chats = ChatBoard(
    (known) => laptop.send('POST', 'chats/pull', {
      'revision': known,
    }, const Duration(seconds: 40)),
  );
  late final PluginHost plugins;
  plugins = await PluginHost.start(db, actions, [
    ...buildModules(
      phone: phone,
      partner: partner,
      glossary: glossary,
      commands: commands,
      board: board,
      voice: () => voice,
      others: (ai) => plugins.report(ai),
      voiceNotes: RemoteVoiceNotes(link),
    ),
    ChatsPlugin(chats, phone),
  ], mirror: (op, args, local) => link.mirror('data.$op', args, local));
  voice = VoiceController(
    VoiceCommands(actions, plugins, synonyms: synonyms),
    audio: DesktopAudio(),
    store: store,
  );
  unawaited(voice.load());
  unawaited(board.load());
  unawaited(commands.refresh());
  link.start();
  unawaited(chats.run());
  runApp(
    MiniclawApp(
      actions: actions,
      plugins: plugins,
      voice: voice,
      partner: partner,
      desktop: link,
      onExport: () async {
        final target = await getSaveLocation(
          suggestedName: 'miniclaw-${Day.today().iso}.db',
        );
        if (target == null) return false;
        final bytes = await db.transaction(
          (_) => File(db.path).readAsBytes(),
          exclusive: true,
        );
        await File(target.path).writeAsBytes(bytes, flush: true);
        return true;
      },
      onAddWidget: () {},
      onOpenPlan: () async => (await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'Plan', extensions: ['json']),
        ],
      ))?.readAsString(),
      takeTalkKey: () async => false,
    ),
  );
}
