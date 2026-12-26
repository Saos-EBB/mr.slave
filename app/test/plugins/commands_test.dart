import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miniclaw/kernel/actions.dart';
import 'package:miniclaw/kernel/database.dart';
import 'package:miniclaw/kernel/day.dart';
import 'package:miniclaw/kernel/laptop/job_board.dart';
import 'package:miniclaw/kernel/plugin/plugin_host.dart';
import 'package:miniclaw/kernel/voice/voice.dart';
import 'package:miniclaw/kernel/voice/voice_commands.dart';
import 'package:miniclaw/plugins/claude/claude_plugin.dart';
import 'package:miniclaw/plugins/claude/new_job_page.dart';
import 'package:miniclaw/plugins/commands/command_page.dart';
import 'package:miniclaw/plugins/commands/commands.dart';
import 'package:miniclaw/plugins/commands/commands_page.dart';
import 'package:miniclaw/plugins/commands/commands_plugin.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  sqfliteFfiInit();
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  // Dieselbe Liste, die am Laptop als Vorlage liegt.
  final rows = [
    for (final row in jsonDecode(
      File('../voice-server/commands.example.json').readAsStringSync(),
    ) as List)
      {...row as Map<String, Object?>, 'run': (row['run']! as List).join(' ')},
  ];

  late Map<Object?, Object?> saved;
  late List<String> sent;
  late List<String> finished;
  late Map<String, Object?>? job;
  String? down;
  late JobBoard board;
  late LaptopCommands commands;

  Future<Map<String, Object?>> send(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    if (down case final message?) throw VoiceException(message);
    sent.add('$method $path${body == null ? '' : ' ${body['text']}'}');
    switch ((method, path)) {
      case ('GET', 'commands'):
        return {'commands': rows};
      case ('GET', 'jobs'):
        return {
          'jobs': [?job],
        };
      case ('POST', 'commands'):
        return job = {
          'id': '1',
          'project': 'instantJobbot',
          'text': body!['text'],
          'command': body['text'],
          'state': 'running',
          'result': '',
          'branch': null,
        };
      default:
        return job!..['state'] = 'stopped';
    }
  }

  setUp(() async {
    saved = {};
    sent = [];
    finished = [];
    job = null;
    down = null;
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
    board = JobBoard(
      send: send,
      onFinished: (job) async => finished.add('${job.command}: ${job.result}'),
    );
    commands = await LaptopCommands.load(board);
    await commands.refresh();
    sent.clear();
  });
  tearDown(() => board.dispose());

  test('kennt die Befehle auch ohne Laptop', () async {
    down = 'Voice-Server nicht erreichbar';
    final later = await LaptopCommands.load(board);
    await later.refresh();
    expect(later.all.single.name, 'Jobbot Scrape');
    expect(later.error, 'Voice-Server nicht erreichbar');
  });

  group('Sprache', () {
    late Database db;
    late VoiceCommands voice;
    final now = tz.TZDateTime(vienna, 2026, 12, 27, 12);

    setUp(() async {
      db = await openKernelDatabase(databaseFactoryFfi, inMemoryDatabasePath);
      final actions = EntryActions(db);
      voice = VoiceCommands(
        actions,
        await PluginHost.start(db, actions, [
          CommandsPlugin(commands, board),
          ClaudePlugin(board),
        ]),
      );
    });
    tearDown(() => db.close());

    Future<VoiceOutcome> say(String heard) =>
        voice.run(voice.correct(heard), now);

    for (final heard in const [
      'Jobbot Scrape.',
      'Instantjobbot scrape',
      'Instant Jobbot, scrapen.',
      'Starte den Jobbot.',
      'Kannst du bitte den Jobbot starten?',
      'Such neue Jobs.',
      'Such mir neue Jobs',
      'Claude, Instantjobbot scrape.',
      'Klaude, starte den Jobbot',
    ]) {
      test('fester Befehl: $heard', () async {
        final outcome = await say(heard);
        expect((outcome as VoiceDone).page, isA<CommandPage>());
        // Ohne "Starten" läuft nichts.
        expect(sent, isEmpty);
      });
    }

    test('anderes bleibt, was es war', () async {
      final claude = await say('Claude, schau im Jobbot, was offen ist');
      expect((claude as VoiceDone).page, isA<NewJobPage>());
      for (final heard in [
        'Morgen um 8 Jobbot Scrape anschauen',
        'Morgen neue Jobs suchen',
      ]) {
        final entry = await say(heard);
        expect((entry as VoiceDone).page, isNull, reason: heard);
      }
    });
  });

  testWidgets('erst Starten startet, danach Ergebnis und Meldung', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CommandsPage(commands: commands, board: board),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jobbot Scrape'));
    await tester.pumpAndSettle();
    expect(
      find.text('Startet „npm run scrape“ am Laptop, direkt in instantJobbot.'),
      findsOneWidget,
    );
    expect(sent.where((s) => s.startsWith('POST')), isEmpty);
    await tester.tap(find.text('Starten'));
    await tester.pumpAndSettle();
    expect(sent.where((s) => s.startsWith('POST')), [
      'POST commands Jobbot Scrape',
    ]);

    await tester.tap(find.text('Jobbot Scrape'));
    await tester.pumpAndSettle();
    expect(find.text('Anhalten'), findsOneWidget);
    job!.addAll({'state': 'done', 'result': 'Gesamt: 5 neu'});
    await board.refresh();
    await tester.pumpAndSettle();
    expect(find.text('Zuletzt: fertig'), findsOneWidget);
    expect(find.text('Gesamt: 5 neu'), findsOneWidget);
    expect(find.text('Starten'), findsOneWidget);
    expect(finished, ['Jobbot Scrape: Gesamt: 5 neu']);
  });

  testWidgets('Laptop weg: Grund steht da', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CommandPage(command: commands.all.single, board: board),
      ),
    );
    await tester.pumpAndSettle();
    down = 'Voice-Server nicht erreichbar';
    await tester.tap(find.text('Starten'));
    await tester.pumpAndSettle();
    expect(find.text('Voice-Server nicht erreichbar'), findsOneWidget);
    expect(find.text('Starten'), findsOneWidget);
  });
}
