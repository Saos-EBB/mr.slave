import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miniclaw/kernel/actions.dart';
import 'package:miniclaw/kernel/database.dart';
import 'package:miniclaw/kernel/day.dart';
import 'package:miniclaw/kernel/laptop/job_board.dart';
import 'package:miniclaw/kernel/partner.dart';
import 'package:miniclaw/kernel/plugin/plugin_host.dart';
import 'package:miniclaw/kernel/voice/voice.dart';
import 'package:miniclaw/kernel/voice/voice_commands.dart';
import 'package:miniclaw/plugins/claude/claude_plugin.dart';
import 'package:miniclaw/plugins/claude/jobs_tab.dart';
import 'package:miniclaw/plugins/claude/new_job_page.dart';
import 'package:miniclaw/plugins/claude/project.dart';
import 'package:miniclaw/plugins/messages/messages_plugin.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:timezone/timezone.dart' as tz;

/// Spielt den Laptop.
class _Laptop {
  final jobs = <Map<String, Object?>>[];
  final sent = <String>[];
  String? down;

  Future<Map<String, Object?>> send(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    if (down case final message?) throw VoiceException(message);
    sent.add('$method $path');
    switch ((method, path)) {
      case ('GET', 'projects'):
        return {'projects': _projects};
      case ('GET', 'jobs'):
        return {'jobs': jobs.reversed.toList()};
      case ('POST', 'jobs'):
        final job = {
          ...body!,
          'id': '${jobs.length + 1}',
          'state': 'running',
          'result': '',
          'branch': null,
        };
        jobs.add(job);
        return job;
      default:
        final id = path.split('/')[1];
        return jobs.firstWhere((job) => job['id'] == id)..['state'] = 'stopped';
    }
  }
}

const _projects = [
  ...['mr.slave', 'saosgone', 'myWebLib', 'saos-yt-apk', 'saos-yt'],
  ...['skills', 'ARTEX', 'ARTEXLight', 'loadtest', 'frost-grind'],
];

void main() {
  sqfliteFfiInit();
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  late _Laptop laptop;
  late JobBoard board;
  late List<String> finished;
  late Map<Object?, Object?> saved;

  JobBoard newBoard() => JobBoard(
    send: laptop.send,
    onFinished: (job) async => finished.add('${job.project}: ${job.result}'),
  );

  setUp(() {
    laptop = _Laptop();
    finished = [];
    saved = {};
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('home_widget'),
      (call) async {
        final args = call.arguments as Map;
        if (call.method == 'saveWidgetData') {
          saved[args['id']] = args['data'];
          return true;
        }
        return saved[args['id']];
      },
    );
    board = newBoard();
  });
  tearDown(() => board.dispose());

  test('findet das Projekt im Satz', () {
    for (final (text, project) in const [
      ('Im Projekt Sausgone macht den Button blau', 'saosgone'),
      ('schau in mr slave was offen ist', 'mr.slave'),
      ('er soll in Frostgrint die Tests laufen lassen', 'frost-grind'),
      ('in my web lib aufräumen', 'myWebLib'),
      ('in Artex Light die Doku', 'ARTEXLight'),
      ('in Artex die Doku', 'ARTEX'),
      ('Saos YT APK bauen', 'saos-yt-apk'),
      ('mach die Tests grün', null),
    ]) {
      expect(projectIn(text, _projects), project, reason: text);
    }
  });

  test('Verhörer von Claude', () {
    final plugin = ClaudePlugin(board);
    for (final (heard, meant) in const [
      ('Klaude, mach das', 'Claude, mach das'),
      ('Cloud im Projekt x', 'Claude im Projekt x'),
      ('Sagt Laude, er soll', 'Sagt Claude, er soll'),
      ('Auftrag für Klaude. Schau nach', 'Auftrag für Claude, Schau nach'),
      ('Sag Cloud er soll', 'Sag Claude er soll'),
      ('Cloud-Backup prüfen', 'Cloud-Backup prüfen'),
      ('Morgen Cloud Backup prüfen', 'Morgen Cloud Backup prüfen'),
    ]) {
      expect(plugin.hear(heard), meant);
    }
  });

  group('Sprache', () {
    late Database db;
    late VoiceCommands commands;
    final now = tz.TZDateTime(vienna, 2026, 12, 26, 12);

    setUp(() async {
      db = await openKernelDatabase(databaseFactoryFfi, inMemoryDatabasePath);
      final actions = EntryActions(db);
      commands = VoiceCommands(
        actions,
        await PluginHost.start(db, actions, [
          ClaudePlugin(board),
          MessagesPlugin(partner: Partner(), transcribe: (_) async => ''),
        ]),
      );
    });
    tearDown(() => db.close());

    Future<VoiceOutcome> say(String heard) =>
        commands.run(commands.correct(heard), now);

    for (final (heard, text) in const [
      ('Klaude, räum die Tests auf.', 'Räum die Tests auf'),
      (
        'Cloud im Projekt Sausgone macht den Button blau.',
        'Im Projekt Sausgone macht den Button blau',
      ),
      (
        'Auftrag für Klaude. Schau in x, was offen ist, und schreib es auf.',
        'Schau in x, was offen ist, und schreib es auf',
      ),
      (
        'Sagt Laude, er soll morgen die Tests laufen lassen.',
        'Er soll morgen die Tests laufen lassen',
      ),
      ('Auftrag: Doku kürzen', 'Doku kürzen'),
    ]) {
      test('Auftrag: $heard', () async {
        final outcome = await say(heard);
        final page = (outcome as VoiceDone).page as NewJobPage;
        expect(page.text, text);
        // Ohne "Starten" geht nichts an den Laptop.
        expect(laptop.sent, isEmpty);
      });
    }

    test('Stand', () async {
      Future<String> status() async =>
          (await say('Was macht Klaude?') as VoiceDone).message;
      expect(await status(), 'Noch kein Auftrag');
      await board.start('saosgone', 'x');
      expect(await status(), 'saosgone läuft');
      laptop.jobs.single.addAll({'state': 'done', 'result': 'Ist blau.'});
      expect(await status(), 'saosgone fertig: Ist blau.');
      laptop.down = 'Voice-Server nicht erreichbar';
      expect(await status(), 'Voice-Server nicht erreichbar');
    });
  });

  test('meldet jeden Auftrag einmal, auch nach einem Neustart', () async {
    await board.start('saosgone', 'x');
    await board.refresh();
    expect(finished, isEmpty);
    laptop.jobs.single.addAll({'state': 'done', 'result': 'Ist blau.'});

    final restarted = newBoard();
    addTearDown(restarted.dispose);
    await restarted.load();
    await restarted.refresh();
    expect(finished, ['saosgone: Ist blau.']);
    expect(saved['claude.open'], '');
  });

  testWidgets('erst Starten schickt den Auftrag, danach anhalten', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: JobsTab(board: board)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Neuer Auftrag'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Mach es blau');
    await tester.tap(find.text('Starten'));
    await tester.pumpAndSettle();
    expect(find.text('Wähl ein Projekt'), findsOneWidget);
    expect(laptop.jobs, isEmpty);

    expect(find.text('loadtest'), findsNothing);
    await tester.tap(find.text('Alle zeigen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('loadtest'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Starten'));
    await tester.tap(find.text('Starten'));
    await tester.pumpAndSettle();
    expect(laptop.jobs.single['text'], 'Mach es blau');
    expect(find.text('läuft'), findsOneWidget);

    await tester.tap(find.text('Mach es blau'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anhalten'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anhalten').last);
    await tester.pumpAndSettle();
    expect(find.text('angehalten'), findsOneWidget);
    expect(finished, isEmpty);
  });

  testWidgets('Laptop weg: Grund und nochmal versuchen', (tester) async {
    laptop.down = 'Voice-Server nicht erreichbar';
    await tester.pumpWidget(
      MaterialApp(
        home: NewJobPage(board: board, text: 'In Sausgone aufräumen'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Voice-Server nicht erreichbar'), findsOneWidget);
    laptop.down = null;
    await tester.tap(find.text('Nochmal versuchen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Starten'));
    await tester.pumpAndSettle();
    expect(laptop.jobs.single['project'], 'saosgone');
    // Sonst läuft der Zeitgeber über das Ende des Tests hinaus.
    await board.stop(board.jobs.single);
  });
}
