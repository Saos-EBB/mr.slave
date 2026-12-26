import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miniclaw/kernel/actions.dart';
import 'package:miniclaw/kernel/database.dart';
import 'package:miniclaw/kernel/day.dart';
import 'package:miniclaw/kernel/entry.dart';
import 'package:miniclaw/kernel/device/phone.dart';
import 'package:miniclaw/kernel/partner.dart';
import 'package:miniclaw/kernel/plugin/plugin_host.dart';
import 'package:miniclaw/kernel/voice/synonyms.dart';
import 'package:miniclaw/kernel/voice/voice.dart';
import 'package:miniclaw/kernel/voice/voice_commands.dart';
import 'package:miniclaw/plugins/messages/messages_plugin.dart';
import 'package:miniclaw/plugins/music/music_plugin.dart';
import 'package:miniclaw/plugins/phone/phone_plugin.dart';
import 'package:miniclaw/plugins/report/report_page.dart';
import 'package:miniclaw/plugins/report/report_plugin.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:timezone/timezone.dart' as tz;

class FakePhone extends Phone {
  final calls = <String>[];
  List<PhoneMessage>? all = [];
  var broken = false;

  @override
  Future<List<Contact>> contacts() async => const [
    (name: 'Mama', number: '+436641234567'),
    (name: 'Mama', number: '0732999'),
    (name: 'Anna Berger', number: '0664 111'),
    (name: 'Anna Huber', number: '0664 222'),
    (name: '<3', number: '0664 333'),
    (name: 'Max Muster', number: '0043 1 234'),
  ];

  @override
  Future<List<PhoneMessage>?> messages() async => all;

  @override
  Future<void> allowStorage() async {
    if (!broken) return;
    throw PlatformException(code: 'permission', message: 'Kein Recht');
  }

  @override
  Future<void> openUrl(Uri url, {String? app}) async =>
      calls.add([?app, '$url'].join(' '));

  @override
  Future<void> openApp(String app) async {
    if (broken) throw PlatformException(code: 'app', message: 'fehlt');
    calls.add('app $app');
  }

  @override
  Future<void> playSearch(String app, String query) async =>
      calls.add('play $app $query');

  @override
  Future<void> pressMediaKey(MediaKey key) async =>
      calls.add('key ${key.name}');

  @override
  Future<void> dial(String number) async => calls.add('dial $number');

  @override
  Future<void> setAlarm(int hour, int minute) async =>
      calls.add('alarm $hour:$minute');

  @override
  Future<void> setTimer(Duration length) async =>
      calls.add('timer ${length.inSeconds}');
}

class _FakeAi implements QuestionAnswering {
  @override
  Future<List<String>> findTasks(String messages) async => [
    for (final line in messages.split('\n'))
      if (line.contains('Bitte')) line.split(', ').last,
  ];

  @override
  Future<String> ask(String question, {required String context}) async => 'KI';

  @override
  Future<String> summarize(String messages) async =>
      '${messages.split('\n').length} Zeilen';
}

void main() {
  sqfliteFfiInit();

  // Freitag, 25.12.2026, 21:00.
  final now = tz.TZDateTime(vienna, 2026, 12, 25, 21);
  late FakePhone phone;
  late EntryActions actions;
  late VoiceCommands commands;
  late PluginHost plugins;
  late Directory voiceNotes;
  late int transcribed;
  late bool laptopDown;

  setUp(() async {
    final db = await openKernelDatabase(
      databaseFactoryFfiNoIsolate,
      inMemoryDatabasePath,
    );
    addTearDown(db.close);
    phone = FakePhone();
    transcribed = 0;
    laptopDown = false;
    voiceNotes = await Directory.systemTemp.createTemp('voice-notes-');
    addTearDown(() => voiceNotes.delete(recursive: true));
    actions = EntryActions(db);
    final partner = Partner(name: '<3');
    plugins = await PluginHost.start(db, actions, [
      ReportPlugin(
        others: (ai) => plugins.report(ai),
        today: () => Day.fromDate(now),
      ),
      MessagesPlugin(
        partner: partner,
        phone: phone,
        voiceNotes: voiceNotes,
        transcribe: (audio) async {
          transcribed++;
          if (laptopDown) throw const VoiceException('Laptop weg');
          return 'Ton ${audio.first}';
        },
      ),
      MusicPlugin(phone: phone),
      PhonePlugin(partner: partner, phone: phone, now: () => now),
    ]);
    commands = VoiceCommands(
      actions,
      plugins,
      synonyms: Synonyms({'phone.call': 'funk ... an, beam'}),
    );
  });

  Future<String> say(String text) async =>
      switch (await commands.run(text, now)) {
        VoiceDone(:final message) => message,
        VoiceNotFound(:final message) => 'nicht gefunden: $message',
        VoiceAnswer(:final answer) => 'Antwort: $answer',
        VoiceUnclear(:final text) => 'unklar: $text',
      };

  const wa = 'com.whatsapp https://wa.me';
  for (final (text, call) in const [
    ('Ruf Mama an.', 'dial +436641234567'),
    ('Ruf bitte Anna Huber an', 'dial 0664 222'),
    (
      'Schreib Mama: Ich komme später.',
      '$wa/436641234567?text=Ich+komme+sp%C3%A4ter',
    ),
    (
      'Schreib eine WhatsApp an Anna Berger, bin gleich da',
      '$wa/43664111?text=Bin+gleich+da',
    ),
    ('Schreibe Max auf WhatsApp hallo', '$wa/431234?text=Hallo'),
    ('Ruf Schatz an', 'dial 0664 333'),
    ('ruft meine Frau an.', 'dial 0664 333'),
    ('Rufschatz an.', 'dial 0664 333'),
    ('Rufe Schatz an!', 'dial 0664 333'),
    ('Ruf mal bitte Schatzi an', 'dial 0664 333'),
    ('Schatz anrufen.', 'dial 0664 333'),
    ('Kannst du meine Frau anrufen?', 'dial 0664 333'),
    ('Ich will Mama anrufen', 'dial +436641234567'),
    ('Anruf bei Mama', 'dial +436641234567'),
    ('Ruf Schatzi an.', 'dial 0664 333'),
    ('Ruf meine Frau an', 'dial 0664 333'),
    ('Ruf die Hübsche an', 'dial 0664 333'),
    ('Schreib Schatz: bin gleich da', '$wa/43664333?text=Bin+gleich+da'),
    ('Schreib der Hübschen, hallo', '$wa/43664333?text=Hallo'),
    ('Schreib meiner Frau ich komme', '$wa/43664333?text=Ich+komme'),
    ('Öffne SAOS YT.', 'app dev.saos.yt'),
    ('Öffne YouTube', 'app dev.saos.yt'),
    // So schreibt Whisper die Befehle wirklich.
    ('Teime eine Minute.', 'timer 60'),
    ('Weckt mich um sieben Uhr.', 'alarm 7:0'),
    (
      '»Schreib, Mama, ich komme später.«',
      '$wa/436641234567?text=Ich+komme+sp%C3%A4ter',
    ),
    ('Spielmusik', 'app dev.saos.yt'),
    ('Musikpause.', 'key pause'),
    ('Öffne WhatsApp.', 'app com.whatsapp'),
    ('Mach den Browser auf.', 'app com.brave.browser'),
    ('Spiel Musik.', 'app dev.saos.yt'),
    ('Mach Musik an', 'app dev.saos.yt'),
    ('Spiel Rammstein', 'play dev.saos.yt Rammstein'),
    ('Spiele „Jeanny“ von Falco.', 'play dev.saos.yt Jeanny von Falco'),
    ('Spiel mir das Lied Sonne ab', 'play dev.saos.yt Sonne'),
    ('Öffne youtube.com', 'app dev.saos.yt'),
    ('Pause', 'key pause'),
    ('Mach die Musik aus.', 'key pause'),
    ('Musik weiter', 'key play'),
    ('Nächstes Lied', 'key next'),
    ('Spiel das vorige Lied', 'key previous'),
    ('Öffne orf.at.', 'https://orf.at'),
    ('Such nach Wetter Linz', 'https://search.brave.com/search?q=Wetter+Linz'),
    ('Stell einen Wecker auf 7 Uhr.', 'alarm 7:0'),
    ('Weck mich morgen um 6:45 Uhr', 'alarm 6:45'),
    ('Weck mich um halb acht', 'alarm 7:30'),
    ('Wecker für morgen früh um sieben', 'alarm 7:0'),
    ('Stell mir bitte einen Alarm um 6 Uhr 30', 'alarm 6:30'),
    ('Timer 10 Minuten', 'timer 600'),
    ('Timer 5 min', 'timer 300'),
    ('Timer, 5 Min.', 'timer 300'),
    ('Timer in 5 Minuten', 'timer 300'),
    ('Kannst du bitte einen Timer für 5 Minuten stellen?', 'timer 300'),
    ('Fünf Minuten Timer', 'timer 300'),
    ('5 Minuten', 'timer 300'),
    ('Timer eine halbe Stunde', 'timer 1800'),
    ('Timer eineinhalb Stunden', 'timer 5400'),
    // Auch das macht Whisper aus "Timer".
    ('Teile in 5 Minuten', 'timer 300'),
    ('Keine fünf Minuten.', 'timer 300'),
    ('Keime 5 Min', 'timer 300'),
    ('5 Minuten Timing', 'timer 300'),
    ('Keine eine halbe Stunde.', 'timer 1800'),
    ('Keime 1 Stunde 30 Minuten.', 'timer 5400'),
    ('Stell einen Timer auf eine Stunde', 'timer 3600'),
  ]) {
    test('Handy: $text', () async {
      await say(text);
      expect(phone.calls, [call]);
    });
  }

  for (final (text, call) in const [
    ('Klingel mal Mama an', 'dial +436641234567'),
    ('Klingelt Mama an.', 'dial +436641234567'),
    ('Hey, kannst du mal bei Mama anrufen?', 'dial +436641234567'),
    ('Telefoniere mit meiner Frau', 'dial 0664 333'),
    ('Kannst du mich mit Mama verbinden?', 'dial +436641234567'),
    ('Okay, verbinde mich mit Mama', 'dial +436641234567'),
    ('Sag Mama, ich komme um 8', '$wa/436641234567?text=Ich+komme+um+8'),
    ('Gib Schatz Bescheid, bin da', '$wa/43664333?text=Bin+da'),
    ('Schick Mama eine Nachricht: bin da', '$wa/436641234567?text=Bin+da'),
    ('Mucke an!', 'app dev.saos.yt'),
    ('Kannst du die Musik ausmachen?', 'key pause'),
    ('Ruhe!', 'key pause'),
    ('Skip', 'key next'),
    ('Ich will Rammstein hören', 'play dev.saos.yt Rammstein'),
    ('Leg Sonne auf', 'play dev.saos.yt Sonne'),
    ('WhatsApp aufmachen', 'app com.whatsapp'),
    ('Kannst du orf.at öffnen?', 'https://orf.at'),
    ('Ich muss morgen um 7 Mama anrufen', null),
    ('Hol mich um 7 Uhr aus dem Bett', 'alarm 7:0'),
    ('Eieruhr 5 Minuten', 'timer 300'),
    ('Funk Mama an', 'dial +436641234567'),
    ('Beam Mama', 'dial +436641234567'),
  ]) {
    test('Synonym: $text', () async {
      await say(text);
      expect(phone.calls, [?call]);
    });
  }

  for (final (text, message) in const [
    ('Merk dir Milch kaufen', 'Eingetragen: Milch kaufen, heute'),
    ('Trag Zahnarzt am Montag um 8 ein', 'Eingetragen: Zahnarzt, Montag 8 Uhr'),
    ('Pack Milch kaufen auf die Liste.', 'Eingetragen: Milch kaufen, heute'),
    ('Schreib Milch auf die Liste', 'Eingetragen: Milch, heute'),
    ('Vergiss nicht: Müll rausbringen', 'Eingetragen: Müll rausbringen, heute'),
    ('Vergiss nicht morgen um 8 Müll', 'Eingetragen: Müll, morgen 8 Uhr'),
    ('Ich muss morgen zum Arzt', 'Eingetragen: Zum Arzt, morgen'),
    (
      'Morgen muss ich noch die Küche putzen',
      'Eingetragen: Die Küche putzen, morgen',
    ),
    ('Ich hab die Küche gemacht', 'Erledigt: Küche'),
    ('Hak Küche ab', 'Erledigt: Küche'),
    ('Fertig mit der Küche', 'Erledigt: Küche'),
    ('Küche auf Montag verschieben', 'Verschoben: Küche, Montag'),
    ('Kannst du die Küche löschen?', 'Gelöscht: Küche, heute'),
    ('Sag Küche ab', 'Gelöscht: Küche, heute'),
    ('Weg mit Küche', 'Gelöscht: Küche, heute'),
    ('Morgen Fotos löschen', 'Eingetragen: Fotos löschen, morgen'),
    ('Fotos löschen', 'nicht gefunden: Nicht gefunden: Fotos'),
    ('Sag Bescheid morgen', 'Eingetragen: Sag Bescheid, morgen'),
    ('Milch', 'unklar: Milch'),
  ]) {
    test('Synonym: $text', () async {
      await actions.createEntry(
        Entry(title: 'Küche', date: Day.fromDate(now)),
        source: 'tipp',
      );
      expect(await say(text), message);
      expect(phone.calls, isEmpty);
    });
  }

  // Einträge als "Tag Zeit Titel", Befehle ans Handy davor.
  for (final (text, calls, entries) in const [
    (
      'Ruf Mama an und morgen um 8 Zahnarzt',
      ['dial +436641234567'],
      ['26 08:00 Zahnarzt'],
    ),
    (
      'Morgen um 8 Zahnarzt, um 10 einkaufen und um 12 Mama anrufen.',
      <String>[],
      ['26 08:00 Zahnarzt', '26 10:00 Einkaufen', '26 12:00 Mama anrufen'],
    ),
    (
      'Morgen muss ich Küche putzen, Müll rausbringen und Mama anrufen',
      <String>[],
      ['26 Küche putzen', '26 Müll rausbringen', '26 Mama anrufen'],
    ),
    (
      'Merk dir Milch kaufen, Fotos löschen und Auto waschen',
      <String>[],
      ['25 Milch kaufen', '25 Fotos löschen', '25 Auto waschen'],
    ),
    (
      'Timer 5 Minuten, dann Küche putzen und spiel Rammstein',
      ['timer 300', 'play dev.saos.yt Rammstein'],
      ['25 Küche putzen'],
    ),
    (
      'Zahnarzt morgen um 8 und Training um 9. Mach die Musik aus.',
      ['key pause'],
      ['26 08:00 Zahnarzt', '26 09:00 Training'],
    ),
    (
      'Erinner mich morgen um 8 an den Müll und um 10 an die Wäsche',
      <String>[],
      ['26 08:00 Müll !', '26 10:00 Wäsche !'],
    ),
    (
      'Kannst du Mama anrufen und einen Timer auf 5 Minuten stellen?',
      ['dial +436641234567', 'timer 300'],
      <String>[],
    ),
    (
      'Timer 10 Minuten und schreib Mama, ich koche und komme um 8',
      ['timer 600', '$wa/436641234567?text=Ich+koche+und+komme+um+8'],
      <String>[],
    ),
    // Eine einzige Aufgabe.
    ('Morgen Milch und Brot kaufen', <String>[], ['26 Milch und Brot kaufen']),
    (
      'Morgen frische Milch, Brot und Eier kaufen',
      <String>[],
      ['26 Frische Milch, Brot und Eier kaufen'],
    ),
    ('Merk dir Milch, Brot und Eier', <String>[], ['25 Milch, Brot und Eier']),
    (
      'Essen morgen mit Anna und Max um 19 Uhr',
      <String>[],
      ['26 19:00 Essen mit Anna und Max'],
    ),
    (
      'Zahnarzt morgen um 8 und Mama anrufen',
      <String>[],
      ['26 08:00 Zahnarzt und Mama anrufen'],
    ),
    ('Timer 1 Stunde und 30 Minuten', ['timer 5400'], <String>[]),
    ('Spiel Sonne und Mond', ['play dev.saos.yt Sonne und Mond'], <String>[]),
    (
      'Sag Mama, ich komme morgen und ruf Max an',
      ['$wa/436641234567?text=Ich+komme+morgen+und+ruf+Max+an'],
      <String>[],
    ),
  ]) {
    test('Mehrere: $text', () async {
      await say(text);
      expect(phone.calls, calls);
      final found = [
        for (var i = 0; i < 2; i++)
          for (final Occurrence(:entry, :day) in await actions.occurrencesOn(
            Day.fromDate(now).addDays(i),
          ))
            [
              day.utc.day,
              ?entry.time,
              entry.title,
              if (entry.remindMin != null) '!',
            ].join(' '),
      ];
      expect(found, unorderedEquals(entries));
    });
  }

  test('Mehrere: Serie behält ihre Tage', () async {
    await say('Jeden Dienstag und Donnerstag um 20 Uhr Gym');
    final tuesday = await actions.occurrencesOn(Day(2026, 12, 29));
    expect(tuesday.single.entry.weekdays, {2, 4});
  });

  test('Mehrere: eine Meldung, ein Rückgängig für alles', () async {
    final outcome = await commands.run(
      'Morgen um 8 Zahnarzt, ruf Xaver an und um 10 einkaufen',
      now,
    ) as VoiceDone;
    expect(
      outcome.message,
      'Eingetragen: Zahnarzt, morgen 8 Uhr. Kein Kontakt gefunden: Xaver. '
      'Eingetragen: Einkaufen, morgen 10 Uhr.',
    );
    await outcome.undo!();
    expect(await actions.occurrencesOn(Day(2026, 12, 26)), isEmpty);
  });

  test('Mehrere: Unklares kommt ins Formular, der Rest ist erledigt', () async {
    final outcome = await commands.run(
      'Timer 5 Minuten und Zahnarzt anrufen',
      now,
    ) as VoiceDone;
    expect(phone.calls, ['timer 300']);
    expect(outcome.unclear, 'Zahnarzt anrufen');
  });

  group('Zusammenfassen', () {
    PhoneMessage message(MessageApp app, String sender, String text) =>
        (app: app, sender: sender, text: text, time: now, isNew: true);

    setUp(
      () => phone.all = [
        message(MessageApp.whatsApp, '<3', 'Kommst du?\nBitte'),
        message(MessageApp.telegram, 'Max (Gruppe Ball)', 'haha'),
        message(MessageApp.gmail, 'Energie AG', 'Rechnung'),
      ],
    );

    Future<VoiceOutcome> ask(String text) =>
        commands.run(text, now, ai: _FakeAi());

    const partner = 'WhatsApp 25.12. 21:00, Schatz: Kommst du? Bitte';
    const max = 'Telegram 25.12. 21:00, Max (Gruppe Ball): haha';
    const mail = 'Mail 25.12. 21:00, Energie AG: Rechnung';
    for (final (text, lines) in const [
      ('Was habe ich verpasst?', [partner, max, mail]),
      ("Was gibt's Neues?", [partner, max, mail]),
      ('Fass meine Mails zusammen.', [mail]),
      ('Kannst du mir die E-Mails zusammenfassen?', [mail]),
      ('Fasse die Chats zusammen', [partner, max]),
      ('Fass WhatsApp und Mails zusammen', [partner, mail]),
      ('Fass die Nachrichten von meiner Frau zusammen', [partner]),
    ]) {
      test(text, () async {
        final answer = await ask(text) as VoiceAnswer;
        expect(answer.answer, '${lines.length} Zeilen');
        expect(answer.details, lines.join('\n'));
      });
    }

    test('nichts Neues, kein Zugriff, zu viel auf einmal', () async {
      expect(
        (await ask('Fass die SMS zusammen') as VoiceDone).message,
        'In den letzten 24 Stunden ist dazu nichts gekommen',
      );
      phone.all = List.filled(
        20,
        message(MessageApp.gmail, 'Shop', 'x' * 2000),
      );
      final answer = await ask('Fass alles zusammen') as VoiceAnswer;
      expect(answer.answer, '11 Zeilen 9 ältere fehlen.');
      phone.all = null;
      expect(
        (await ask('Fass alles zusammen') as VoiceDone).message,
        contains('einschalten'),
      );
    });

    test('"Fass den Bericht zusammen" ist keine Nachricht', () async {
      expect(await ask('Fass den Bericht zusammen'), isA<VoiceUnclear>());
    });
  });

  test('Module lassen sich einzeln abschalten', () async {
    Future<void> turnOff(String id) => plugins.setEnabled(
      plugins.plugins.singleWhere((plugin) => plugin.id == id),
      false,
    );
    await turnOff('music');
    expect(await say('Mucke an'), 'unklar: Mucke an');
    await say('Ruf Mama an');
    await turnOff('messages');
    expect(await say('Schreib Mama: hallo'), startsWith('unklar'));
    await turnOff('phone');
    expect(await say('Ruf Mama an'), startsWith('unklar'));
    expect(phone.calls, ['dial +436641234567']);
  });

  test('Jedes eingebaute Synonym führt zu seinem Befehl', () {
    final synonyms = Synonyms();
    for (final action in commands.spokenActions) {
      for (final phrase in action.synonyms) {
        final spoken = phrase.replaceAll('…', 'Xaver');
        expect(synonyms.rewrite(action, spoken), isNotNull, reason: phrase);
      }
    }
  });

  test('mehrere Kontakte: fragt nach, statt zu raten', () async {
    expect(
      await say('Ruf Anna an'),
      'Nicht eindeutig: Anna Berger, Anna Huber',
    );
    expect(await say('Ruf Xaver an'), 'Kein Kontakt gefunden: Xaver');
    expect(phone.calls, isEmpty);
  });

  test('"morgen" für einen Wecker, der heute noch läuten würde', () async {
    expect(await say('Weck mich morgen um 23 Uhr'), contains('24 Stunden'));
    expect(phone.calls, isEmpty);
  });

  group('Sprachnachrichten', () {
    /// Ogg mit [seconds] Länge. Das erste Byte sagt, welche Datei es ist.
    Future<void> file(int id, double seconds, DateTime time) async {
      final week = await Directory('${voiceNotes.path}/202652').create();
      final samples = ByteData(8)
        ..setInt64(0, (seconds * 48000).round(), Endian.little);
      final file = File('${week.path}/PTT-$id.opus');
      await file.writeAsBytes([
        ...[id, ...'OggS'.codeUnits, 0, 4, ...samples.buffer.asUint8List()],
        ...List.filled(20, 0),
      ]);
      await file.setLastModified(time);
    }

    PhoneMessage voice(String sender, String length, DateTime time) => (
      app: MessageApp.whatsApp,
      sender: sender,
      text: '🎤 Hat eine Sprachnachricht gesendet$length',
      time: time,
      isNew: true,
    );
    DateTime ago(int minutes) => now.subtract(Duration(minutes: minutes));

    test('findet die Datei über Länge und Uhrzeit, hört sie einmal', () async {
      await file(1, 12.4, ago(300));
      await file(2, 5.2, ago(30));
      await file(3, 12.6, ago(29));
      phone.all = [voice('<3', ' (0:12)', ago(30)), voice('Mama', '', ago(29))];
      expect(
        await say('Nachrichten lesen'),
        'Schatz: Sprachnachricht: Ton 3. Mama: Sprachnachricht: Ton 2.',
      );
      await say('Hör die Sprachnachrichten ab');
      expect(transcribed, 2);
    });

    for (final text in const [
      'Mach mir einen Bericht, was in den Voicemessages steht.',
      'Kannst du mir einen Bericht machen, was in den Voice Messages steht?',
      'Mach mir einen Bericht über die Sprachnachrichten',
      'Was steht in den Sprachnachrichten?',
      'Fass die Sprachnachrichten von Mama zusammen',
    ]) {
      test(text, () async {
        await file(1, 5, ago(30));
        phone.all = [
          voice('Mama', ' (0:05)', ago(30)),
          (
            app: MessageApp.whatsApp,
            sender: 'Mama',
            text: 'getippt',
            time: ago(20),
            isNew: true,
          ),
        ];
        final answer =
            await commands.run(text, now, ai: _FakeAi()) as VoiceAnswer;
        expect(answer.answer, '1 Zeilen');
        expect(answer.details, endsWith('Mama: Sprachnachricht: Ton 1'));
      });
    }

    test('drei kurz hintereinander, wie sie am Handy ankamen', () async {
      final first = ago(30);
      DateTime after(int seconds) => first.add(Duration(seconds: seconds));
      await file(1, 4.09, first);
      await file(2, 2.29, after(18));
      await file(3, 4.03, after(101));
      phone.all = [
        voice('<3', ' (0:04)', first),
        voice('<3', ' (0:02)', after(17)),
        voice('<3', ' (0:04)', after(100)),
        (
          app: MessageApp.whatsApp,
          sender: '<3',
          text: 'Hast du meine Sprachnachricht (0:04) gehört?',
          time: after(120),
          isNew: true,
        ),
      ];
      expect(
        await say('Hör die Sprachnachrichten ab'),
        'Schatz: Sprachnachricht: Ton 1. Schatz: Sprachnachricht: Ton 2. '
        'Schatz: Sprachnachricht: Ton 3.',
      );
    });

    test('zwei gleich lange: nicht sicher', () async {
      await file(1, 5, ago(30));
      await file(2, 5, ago(30).add(const Duration(seconds: 10)));
      phone.all = [voice('Mama', ' (0:05)', ago(30))];
      expect(
        await say('Was hat Mama geschrieben?'),
        'Mama: Sprachnachricht, Absender nicht sicher: Ton 1.',
      );
    });

    test('Datei fehlt, Laptop weg, kein Recht', () async {
      phone.all = [voice('Mama', ' (0:05)', ago(30))];
      expect(await say('Nachrichten lesen'), contains('noch nicht da'));
      await file(1, 5, ago(30));
      laptopDown = true;
      expect(await say('Nachrichten lesen'), contains('Laptop weg'));
      phone.broken = true;
      expect(await say('Nachrichten lesen'), contains('Kein Recht'));
    });
  });

  group('Bericht', () {
    PhoneMessage message(String sender, String text, {bool isNew = true}) => (
      app: sender == 'Shop' ? MessageApp.gmail : MessageApp.whatsApp,
      sender: sender,
      text: text,
      time: now,
      isNew: isNew,
    );
    Future<VoiceDone> report(String text, {QuestionAnswering? ai}) async =>
        await commands.run(text, now, ai: ai) as VoiceDone;

    test('Termine, Aufgaben, Chats, Mails', () async {
      await say('Zahnarzt morgen um 14 Uhr');
      phone.all = [
        message('Mama', 'Bitte anrufen', isNew: false),
        message('<3', 'Bin da'),
        message('Shop', 'Rabatt\nNur heute'),
      ];
      final done = await report('Mach mir einen Bericht', ai: _FakeAi());
      expect(
        done.message,
        'Termine und Aufgaben. Für heute ist alles erledigt. '
        'Morgen: 14 Uhr: Zahnarzt. '
        'Zu tun aus Nachrichten. Mama: Bitte anrufen. '
        'Neue Chats. 1 Zeilen. Neue Mails. Shop: Rabatt.',
      );
      expect(done.aloud, isTrue);
      final page = done.page! as ReportPage;
      expect(page.parts.last.details, contains('Schatz: Bin da'));
    });

    test('nichts los, KI weg', () async {
      phone.all = [];
      expect((await report('Was ist los?')).message, contains('Keine'));
      phone.all = [message('Mama', 'Bitte anrufen')];
      expect((await report('Was ist los?')).message, contains('nicht verb'));
    });

    for (final text in const [
      'Bericht',
      'Gib mir bitte den Tagesbericht.',
      'Mach mir einen Bericht, was ist los und welche Mails sind neu.',
      'Was muss ich machen?',
      'What to do?',
      'Kannst du mir einen Bericht machen?',
      'Gib mir ein Update',
      'Mach mir einen Bericht über heute',
    ]) {
      test(text, () async => expect((await report(text)).page, isNotNull));
    }

    test('ein Eintrag bleibt ein Eintrag', () async {
      expect(
        await say('Morgen Bericht schreiben'),
        'Eingetragen: Bericht schreiben, morgen',
      );
      expect(
        await say('Bericht von Max lesen morgen um 8'),
        startsWith('Eingetragen'),
      );
      phone.all = [message('Shop', 'Rabatt')];
      expect(await say('Welche Mails sind neu?'), 'Shop: Rabatt.');
    });
  });

  group('Vorlesen', () {
    PhoneMessage message(
      String sender,
      String text, {
      MessageApp app = MessageApp.whatsApp,
      bool isNew = true,
    }) => (app: app, sender: sender, text: text, time: now, isNew: isNew);

    setUp(
      () => phone.all = [
        message('Mama', 'Wann kommst du?'),
        message('<3', 'ok'),
        message('Shop', 'Rabatt', app: MessageApp.gmail),
      ],
    );

    const all = 'Mama: Wann kommst du? Schatz: ok.';
    for (final (text, spoken) in const [
      ('Lies WhatsApp vor.', all),
      ('Lies mir meine neuen WhatsApp-Nachrichten vor', all),
      ('Nachrichten lesen', all),
      ('Liest die Nachrichten vor', all),
      ('Kannst du mir die Nachrichten vorlesen?', all),
      ('Hat wer geschrieben?', all),
      ('Neue Nachrichten', all),
      ('Lies die Nachrichten von meiner Frau vor', 'Schatz: ok.'),
      ('Was hat Mama geschrieben?', 'Mama: Wann kommst du?'),
      ('Hat Schatz geschrieben?', 'Schatz: ok.'),
      ('Lies die letzte Nachricht vor', 'Schatz: ok.'),
      ('Lies meine Mails vor', 'Shop: Rabatt.'),
    ]) {
      test(text, () async => expect(await say(text), spoken));
    }

    test('schon gesehen: die letzten drei', () async {
      phone.all = [
        for (var i = 1; i < 6; i++) message('Mama', '$i', isNew: false),
      ];
      expect(
        await say('Nachrichten lesen'),
        'Nichts Neues. Zuletzt: Mama: 3. Mama: 4. Mama: 5.',
      );
    });

    test('nichts da, kein Zugriff', () async {
      phone.all = [];
      expect(await say('Nachrichten lesen'), contains('nichts gekommen'));
      phone.all = null;
      expect(await say('Nachrichten lesen'), contains('einschalten'));
    });

    test('anderes Lesen bleibt, was es war', () async {
      expect(await say('Buch lesen'), startsWith('unklar'));
      expect(await say('Morgen Buch lesen'), 'Eingetragen: Buch lesen, morgen');
      expect(await say('Was hat Goethe geschrieben?'), startsWith('unklar'));
    });
  });

  test('ohne passenden Kontakt bleibt es ein Eintrag', () async {
    expect(
      await say('Schreib Bewerbung morgen um 8'),
      'Eingetragen: Schreib Bewerbung, morgen 8 Uhr',
    );
  });

  test('Erinnerungen in ein paar Minuten bleiben Einträge', () async {
    for (final text in [
      'Wäsche in 5 Minuten',
      'Erinner mich in 5 Minuten an die Wäsche',
    ]) {
      expect(await say(text), startsWith('Eingetragen: '), reason: text);
    }
    expect(phone.calls, isEmpty);
  });

  test('"Spiel" mit Zeitangabe bleibt ein Eintrag', () async {
    expect(
      await say('Spiel mit dem Kleinen morgen um 10 Uhr'),
      'Eingetragen: Spiel mit dem Kleinen, morgen 10 Uhr',
    );
    expect(phone.calls, isEmpty);
  });

  test('Fehler vom Handy kommt als Meldung', () async {
    phone.broken = true;
    expect(await say('Öffne YouTube'), 'fehlt');
  });

  test('Partner: vorgelesen wird der Rufname, nicht "<3"', () async {
    expect(await say('Ruf Schatzi an'), startsWith('Schatz,'));
  });

  test('Anrufen mit Zeit oder ohne Kontakt ist kein Anruf', () async {
    await say('Morgen um 8 Mama anrufen');
    await say('Erinner mich in 20 Minuten Mama anrufen');
    expect(await say('Zahnarzt anrufen'), 'unklar: Zahnarzt anrufen');
    expect(phone.calls, isEmpty);
  });

  test('Partner: ohne Namen gelten die Rufnamen nicht', () {
    expect(Partner().isCalled('Schatz'), isFalse);
    expect(Partner(name: '<3').isCalled('Frau Müller'), isFalse);
  });
}
