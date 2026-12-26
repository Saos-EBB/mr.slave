import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:miniclaw/kernel/actions.dart';
import 'package:miniclaw/kernel/database.dart';
import 'package:miniclaw/kernel/day.dart';
import 'package:miniclaw/kernel/entry.dart';
import 'package:miniclaw/kernel/plugin/plugin_host.dart';
import 'package:miniclaw/kernel/voice/laptop_voice.dart';
import 'package:miniclaw/kernel/voice/parser.dart';
import 'package:miniclaw/kernel/voice/speech.dart';
import 'package:miniclaw/kernel/voice/voice.dart';
import 'package:miniclaw/kernel/voice/voice_commands.dart';
import 'package:miniclaw/plugins/training/training_plugin.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FakeAi implements QuestionAnswering {
  @override
  Future<List<String>> findTasks(String messages) async => const [];

  String? question;
  var context = '';

  @override
  Future<String> ask(String question, {required String context}) async {
    this.question = question;
    this.context = context;
    return 'Antwort';
  }

  @override
  Future<String> summarize(String messages) async => messages;
}

void main() {
  sqfliteFfiInit();
  final friday = Day(2026, 12, 25);
  final now = friday.at('10:15');

  group('Befehle', () {
    late Database db;
    late EntryActions actions;
    late VoiceCommands commands;

    setUp(() async {
      db = await openKernelDatabase(databaseFactoryFfi, inMemoryDatabasePath);
      actions = EntryActions(db);
      final plugins = await PluginHost.start(db, actions, [TrainingPlugin()]);
      commands = VoiceCommands(actions, plugins);
      for (final title in ['Küche sauber', 'Müll raus', 'Müll trennen']) {
        await actions.createEntry(
          Entry(title: title, date: friday),
          source: 'tipp',
        );
      }
    });
    tearDown(() => db.close());

    Future<VoiceDone> done(String text) async =>
        await commands.run(text, now) as VoiceDone;

    test('eintragen, bestätigen, rückgängig', () async {
      final outcome = await done('Zahnarzt am 29.12. um 14 Uhr');
      expect(outcome.message, 'Eingetragen: Zahnarzt, Dienstag 14 Uhr');
      final row = (await db.query('entry', where: "source = 'voice'")).single;
      expect(row['title'], 'Zahnarzt');
      await outcome.undo!();
      expect(await db.query('entry', where: "source = 'voice'"), isEmpty);
    });

    test('abhaken nur bei genau einem Treffer', () async {
      expect((await done('Küche erledigt')).message, 'Erledigt: Küche sauber');
      for (final text in ['Küche erledigt', 'Müll erledigt', 'Bad erledigt']) {
        expect(await commands.run(text, now), isA<VoiceNotFound>());
      }
      expect(await db.query('completion'), hasLength(1));
    });

    test('Training per Sprache, Rückgängig trifft nur diesen Satz', () async {
      final outcome = await done('Training Bankdrücken 3 mal 8 mit 60.');
      expect(outcome.message, 'Training: Bankdrücken, 3 mal 8 mit 60 Kilo');
      final row = (await db.query(setTable)).single;
      expect((row['exercise'], row['kg'], row['reps']), ('Bankdrücken', 60, 8));
      await outcome.undo!();
      expect(await db.query(setTable), isEmpty);
      expect(await actions.occurrencesOn(friday), hasLength(3));
    });

    test('verschieben und löschen, mit Rückgängig', () async {
      await actions.createEntry(
        Entry(
          title: 'Zahnarzt',
          date: Day(2026, 12, 29),
          time: '14:00',
          remindMin: 30,
        ),
        source: 'tipp',
      );
      Future<Entry> dentist() async => Entry.fromRow(
        (await db.query('entry', where: "title = 'Zahnarzt'")).single,
      );

      final moved = await done('Verschieb Zahnarzt auf Mittwoch um 9 Uhr');
      expect(moved.message, 'Verschoben: Zahnarzt, Mittwoch 9 Uhr');
      var entry = await dentist();
      expect((entry.date?.iso, entry.time), ('2026-12-30', '09:00'));
      expect(entry.remindMin, 30);

      await done('Verschieb Zahnarzt auf 10 Uhr');
      entry = await dentist();
      expect((entry.date?.iso, entry.time), ('2026-12-30', '10:00'));

      final past = await commands.run('Verschieb Zahnarzt auf heute', now);
      expect(past, isA<VoiceNotFound>());

      final deleted = await done('Lösch den Termin Zahnarzt');
      expect(deleted.message, 'Gelöscht: Zahnarzt, Mittwoch');
      expect(await actions.occurrencesOn(Day(2026, 12, 30)), isEmpty);
      await deleted.undo!();
      expect(await actions.occurrencesOn(Day(2026, 12, 30)), hasLength(1));
      expect(await commands.run('Lösch Müll', now), isA<VoiceNotFound>());
    });

    test('Serien: nur das nächste Mal', () async {
      await actions.createEntry(
        Entry(title: 'Gym', weekdays: {2}, time: '20:00'),
        source: 'tipp',
      );
      await done('Verschieb Gym auf Mittwoch');
      expect(await actions.occurrencesOn(Day(2026, 12, 29)), isEmpty);
      expect(await actions.occurrencesOn(Day(2026, 12, 30)), hasLength(1));
      expect(await actions.occurrencesOn(Day(2027, 1, 5)), hasLength(1));
      await actions.undoLast();
      expect((await done('Lösch Gym')).message, 'Fällt aus: Gym, Dienstag');
      expect(await actions.occurrencesOn(Day(2026, 12, 29)), isEmpty);
      expect(await actions.occurrencesOn(Day(2027, 1, 5)), hasLength(1));
    });

    test('Fragen gehen mit den Terminen an die KI', () async {
      await actions.createEntry(
        Entry(title: 'Zahnarzt', date: Day(2026, 12, 26), time: '14:30'),
        source: 'tipp',
      );
      final ai = _FakeAi();
      final outcome = await commands.run('Was steht heute an?', now, ai: ai);
      expect((outcome as VoiceAnswer).answer, 'Antwort');
      expect(ai.question, 'Was steht heute an');
      expect(
        ai.context,
        startsWith(
          'Jetzt ist Freitag, 25. Dezember 2026, 10:15 Uhr.\n'
          'Kalender:\n'
          '- Freitag, 25. Dezember (heute): Küche sauber; Müll raus; '
          'Müll trennen\n'
          '- Samstag, 26. Dezember (morgen): 14:30 Uhr Zahnarzt\n'
          '- Sonntag, 27. Dezember: nichts\n',
        ),
      );
      expect('\n'.allMatches(ai.context), hasLength(9));
      // Ohne KI kommt der Text ins Formular.
      expect(await commands.run('Was ist das?', now), isA<VoiceUnclear>());
    });

    test('Frage nach einem Befehl, Frage mit "und" bleibt ganz', () async {
      final ai = _FakeAi();
      final outcome = await commands.run(
        'Küche erledigt und was steht morgen an?',
        now,
        ai: ai,
      );
      expect(
        (outcome as VoiceAnswer).answer,
        'Erledigt: Küche sauber. Antwort.',
      );
      expect(ai.question, 'was steht morgen an');
      await commands.run('Was soll ich um 8 und um 9 essen?', now, ai: ai);
      expect(ai.question, 'Was soll ich um 8 und um 9 essen');
    });

    test('Befehle gehen nicht an die KI', () async {
      final ai = _FakeAi();
      for (final text in [
        'Zahnarzt morgen um 8 Uhr?',
        'Küche erledigt?',
        'Training Bankdrücken 3 mal 8 mit 60',
        'Habe morgen um 9 Uhr Werkstatt',
      ]) {
        expect(await commands.run(text, now, ai: ai), isA<VoiceDone>());
      }
      expect(ai.question, isNull);
    });

    test('nimmt den Namen aus dem Plan', () async {
      await done('Training latzug 4 x 12 mit 52,5 kg');
      final row = (await db.query(setTable)).single;
      expect((row['exercise'], row['kg']), ('Latzug', 52.5));
    });
  });

  test('erkennt Fragen', () {
    for (final (text, question) in const [
      ('Wie hoch ist der Großglockner?', 'Wie hoch ist der Großglockner'),
      ('Muss ich morgen um 8 zum Arzt?', 'Muss ich morgen um 8 zum Arzt'),
      ('Was ist heute los?', 'Was ist heute los'),
      ('Und was ist morgen los?', 'Und was ist morgen los'),
      ('Was is heute los', 'Was is heute los'),
      ('Erklär mir Photosynthese.', 'Erklär mir Photosynthese'),
      ('Frag die KI, Hauptstadt von Peru', 'Hauptstadt von Peru'),
      ('Wasser kaufen morgen', null),
      ('Werkstatt morgen um 9', null),
      ('Muss morgen zum Arzt', null),
      ('Milch', null),
    ]) {
      expect(parseQuestion(text), question, reason: text);
    }
  });

  test('Texte zum Vorlesen', () {
    expect(
      createdText(Entry(title: 'Gym', weekdays: {2, 4}, time: '20:30'), friday),
      'Eingetragen: Gym, jeden Dienstag und Donnerstag 20 Uhr 30',
    );
    expect(
      createdText(Entry(title: 'Arzt', date: Day(2027, 1, 3)), friday),
      'Eingetragen: Arzt, Sonntag, 3. Jänner',
    );
    expect(todayText(const []), 'Für heute ist alles erledigt.');
  });

  group('LaptopVoice', () {
    test('verlangt https, außer am Gerät selbst', () {
      expect(
        () => LaptopVoice(url: Uri.parse('http://laptop.ts.net'), token: 't'),
        throwsA(isA<VoiceException>()),
      );
      LaptopVoice(url: Uri.parse('http://127.0.0.1:8095'), token: 't');
    });

    test('schickt Token und WAV, meldet Fehler lesbar', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        final ok = request.headers.value('authorization') == 'Bearer gut';
        final body = await request.expand((c) => c).toList();
        request.response.statusCode = ok ? 200 : 401;
        request.response.add('{"text":"${body.length} Bytes"}'.codeUnits);
        await request.response.close();
      });
      LaptopVoice voice(String token, int port) =>
          LaptopVoice(url: Uri.parse('http://127.0.0.1:$port'), token: token);
      Matcher fails(String message) => throwsA(
        isA<VoiceException>().having((e) => e.message, 'message', message),
      );

      final good = voice('gut', server.port);
      expect(await good.transcribe(Uint8List(5)), '5 Bytes');
      await expectLater(
        voice('schlecht', server.port).check(),
        fails('Token stimmt nicht'),
      );
      await server.close(force: true);
      await expectLater(good.check(), fails('Voice-Server nicht erreichbar'));
    });
  });
}
