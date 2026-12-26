import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miniclaw/kernel/actions.dart';
import 'package:miniclaw/kernel/database.dart';
import 'package:miniclaw/kernel/day.dart';
import 'package:miniclaw/kernel/entry.dart';
import 'package:miniclaw/kernel/plugin/plugin_host.dart';
import 'package:miniclaw/kernel/plan_import.dart';
import 'package:miniclaw/kernel/partner.dart';
import 'package:miniclaw/kernel/ui/app.dart';
import 'package:miniclaw/kernel/voice/audio.dart';
import 'package:miniclaw/kernel/voice/voice_commands.dart';
import 'package:miniclaw/kernel/voice/voice_controller.dart';
import 'package:miniclaw/plugins/glossary/glossary.dart';
import 'package:miniclaw/plugins/glossary/glossary_plugin.dart';
import 'package:miniclaw/plugins/training/training_plugin.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _SilentAudio extends Audio {
  @override
  Future<bool> hasHeadphones() async => false;
  @override
  Future<void> stop() async {}
}

void main() {
  sqfliteFfiInit();
  final tuesday = Day(2027, 1, 5);
  late Database db;
  late EntryActions actions;
  late PluginHost plugins;
  late VoiceController voice;

  /// Lässt echte Datenbank-Futures durchlaufen und zeichnet neu.
  String? planFile;
  var talkKey = false;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      db = await openKernelDatabase(
        databaseFactoryFfiNoIsolate,
        inMemoryDatabasePath,
      );
      actions = EntryActions(db);
      await actions.importPlan(
        parsePlan(File('../seed/seed.json').readAsStringSync()),
      );
      plugins = await PluginHost.start(db, actions, [
        TrainingPlugin(),
        GlossaryPlugin(Glossary()),
      ]);
      voice = VoiceController(
        VoiceCommands(actions, plugins),
        audio: _SilentAudio(),
      );
    });
    addTearDown(() => db.close());
    await tester.pumpWidget(
      MiniclawApp(
        actions: actions,
        plugins: plugins,
        voice: voice,
        partner: Partner(),
        onExport: () async => true,
        onAddWidget: () {},
        onOpenPlan: () async => planFile,
        takeTalkKey: () async {
          final pressed = talkKey;
          talkKey = false;
          return pressed;
        },
        today: () => tuesday,
      ),
    );
    await settle(tester);
  }

  Future<List<Occurrence>> on(WidgetTester tester, Day day) async =>
      (await tester.runAsync(() => actions.occurrencesOn(day)))!;

  testWidgets('Heute zeigt den Dienstag aus dem Seed, in Reihenfolge', (
    tester,
  ) async {
    await start(tester);
    expect(
      [for (final o in await on(tester, tuesday)) o.entry.title],
      ['Projekt', 'Abendessen', 'Gassi', 'Küche sauber', 'Gym', 'Im Bett'],
    );
    expect(find.text('Dienstag, 5.1.'), findsOneWidget);
    expect(find.text('Gym'), findsOneWidget);
    expect(find.text('20:00 · 120 min · training'), findsOneWidget);
  });

  testWidgets('Abhaken und Rückgängig, Seed bleibt', (tester) async {
    await start(tester);
    Future<bool> done() async => (await on(
      tester,
      tuesday,
    )).firstWhere((o) => o.entry.title == 'Gassi').done;

    await tap(tester, find.bySemanticsLabel('Gassi erledigt'));
    expect(await done(), isTrue);
    await tap(tester, find.text('Rückgängig'));
    expect(await done(), isFalse);
    expect(await tester.runAsync(actions.undoLast), isFalse);
    expect(await on(tester, tuesday), hasLength(6));
  });

  testWidgets('Eintrag anlegen, ohne Titel kommt eine Meldung', (tester) async {
    await start(tester);
    await tap(tester, find.byTooltip('Neuer Eintrag'));
    await tap(tester, find.text('Speichern'));
    expect(find.text('Titel fehlt'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'Zahnarzt');
    await tap(tester, find.text('Speichern'));
    expect(find.text('Eingetragen: Zahnarzt'), findsOneWidget);
    expect(find.text('Zahnarzt'), findsOneWidget);
  });

  testWidgets('Serie löschen nur nach Bestätigung', (tester) async {
    await start(tester);
    await tap(tester, find.text('Gym'));
    await tester.dragUntilVisible(
      find.text('Serie löschen'),
      find.byType(ListView),
      const Offset(0, -200),
    );
    await tap(tester, find.text('Serie löschen'));
    await tap(tester, find.text('Abbrechen'));
    expect(await on(tester, tuesday), hasLength(6));

    await tap(tester, find.text('Serie löschen'));
    await tap(tester, find.text('Löschen'));
    expect(await on(tester, tuesday), hasLength(5));
  });

  testWidgets('Serie ändern nur nach Bestätigung', (tester) async {
    await start(tester);
    await tap(tester, find.text('Gym'));
    await tester.enterText(find.byType(TextField).first, 'Studio');
    await tap(tester, find.text('Speichern'));
    await tap(tester, find.text('Serie ändern'));
    expect(find.text('Studio'), findsOneWidget);
  });

  testWidgets('Einen Serientag auslassen', (tester) async {
    await start(tester);
    await tap(tester, find.text('Gym'));
    await tap(tester, find.text('Auslassen'));
    expect(find.text('Gym'), findsNothing);
    expect(await on(tester, tuesday.addDays(7)), hasLength(6));
  });

  testWidgets('Kalender: Monat blättern, Tag antippen, dort eintragen', (
    tester,
  ) async {
    await start(tester);
    Finder cell(String iso) => find.byKey(ValueKey(iso));
    await tap(tester, find.text('Kalender'));
    expect(find.text('Jänner 2027'), findsOneWidget);
    // Volle Wochen: 28.12. bis 31.1.
    expect(cell('2026-12-28'), findsOneWidget);
    expect(cell('2026-12-27'), findsNothing);
    expect(cell('2027-01-31'), findsOneWidget);
    expect(cell('2027-02-01'), findsNothing);
    expect(find.text('Dienstag, 5.1.'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Dienstag, 5.1., 6 eingetragen'),
      findsOneWidget,
    );

    await tap(tester, find.byTooltip('Nächster Monat'));
    expect(find.text('Februar 2027'), findsOneWidget);
    expect(find.text('Montag, 1.2.'), findsOneWidget);
    await tap(tester, find.byTooltip('Voriger Monat'));
    expect(find.text('Dienstag, 5.1.'), findsOneWidget);
    await tap(tester, find.byTooltip('Voriger Monat'));
    expect(find.text('Dezember 2026'), findsOneWidget);

    await tap(tester, cell('2026-12-30'));
    expect(find.text('Mittwoch, 30.12.'), findsOneWidget);
    final before = (await on(tester, Day(2026, 12, 30))).length;
    await tap(tester, find.byTooltip('Neuer Eintrag'));
    await tester.enterText(find.byType(TextField).first, 'Zahnarzt');
    await tap(tester, find.text('Speichern'));
    expect(await on(tester, Day(2026, 12, 30)), hasLength(before + 1));
    expect(
      find.bySemanticsLabel('Mittwoch, 30.12., ${before + 1} eingetragen'),
      findsOneWidget,
    );
  });

  testWidgets('Uhrzeit eintippen, auch bei kleiner Systemschrift', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 0.8;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await start(tester);
    await tap(tester, find.byTooltip('Neuer Eintrag'));
    await tester.enterText(find.byType(TextField).first, 'Zahnarzt');
    await tap(tester, find.text('Uhrzeit'));
    final fields = find.descendant(
      of: find.byType(TimePickerDialog),
      matching: find.byType(EditableText),
    );
    await tester.enterText(fields.first, '14');
    await tester.enterText(fields.last, '05');
    await tap(tester, find.text('OK'));
    await tap(tester, find.text('Speichern'));
    final saved = await on(tester, tuesday);
    expect(
      saved.firstWhere((o) => o.entry.title == 'Zahnarzt').entry.time,
      '14:05',
    );
  });

  testWidgets('Gym abhaken fragt Werte ab und zeigt sie im Verlauf', (
    tester,
  ) async {
    await start(tester);
    await tap(tester, find.bySemanticsLabel('Gym erledigt'));
    Finder field(String key) => find.byKey(ValueKey(key));
    await tester.enterText(field('Brustpresse flach.kg'), '62,5');
    await tester.enterText(field('Brustpresse flach.reps'), '12');
    await tester.enterText(field('cardio.intensity'), '11');
    await tap(tester, find.text('Erledigt'));
    expect(find.text('1 bis 10'), findsOneWidget);

    await tester.enterText(field('cardio.intensity'), '7');
    await tap(tester, find.text('Erledigt'));
    expect(find.text('Erledigt: Gym'), findsOneWidget);

    await tap(tester, find.text('Training'));
    await tap(tester, find.text('Di'));
    expect(find.text('62,5'), findsOneWidget);
    expect(find.text('5.1.'), findsWidgets);

    await tap(tester, find.text('Rückgängig'));
    expect(find.text('62,5'), findsNothing);
  });

  testWidgets('Plugin aus: Gym lässt sich normal abhaken, Tab ist weg', (
    tester,
  ) async {
    await start(tester);
    await tap(tester, find.bySemanticsLabel('Einstellungen'));
    await tap(tester, find.text('Aus').first);
    expect(find.text('Training'), findsOneWidget);

    await tap(tester, find.text('Heute'));
    await tap(tester, find.bySemanticsLabel('Gym erledigt'));
    expect(find.text('Erledigt: Gym'), findsOneWidget);
  });

  testWidgets('Mikro ohne Server: Hinweis statt Aufnahme', (tester) async {
    await start(tester);
    await tap(tester, find.byTooltip('Einsprechen'));
    expect(
      find.text('Voice-Server in den Einstellungen eintragen'),
      findsOneWidget,
    );
    expect(find.text('Rückgängig'), findsNothing);
  });

  testWidgets('Nicht verstandene Sprache landet im Formular', (tester) async {
    await start(tester);
    voice.onOutcome!(const VoiceUnclear('halb neun irgendwas'), null);
    await settle(tester);
    expect(find.text('Neuer Eintrag'), findsOneWidget);
    expect(find.text('halb neun irgendwas'), findsOneWidget);
  });

  testWidgets('Antwort der KI bleibt stehen, bis sie zu ist', (tester) async {
    await start(tester);
    // Länger als der Bildschirm, darf nicht überlaufen.
    voice.onOutcome!(VoiceAnswer('Wie hoch?', 'Sehr hoch. ' * 200), null);
    await settle(tester);
    await tester.pump(const Duration(seconds: 30));
    expect(find.textContaining('Wie hoch?'), findsOneWidget);
    await tap(tester, find.text('Schließen'));
    expect(find.textContaining('Wie hoch?'), findsNothing);
  });

  testWidgets('Person für ./todo speichern', (tester) async {
    final saved = <Object?>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('home_widget'), (
      call,
    ) async {
      saved.add((call.arguments as Map)['data']);
      return true;
    });
    messenger.setMockMethodCallHandler(
      const MethodChannel('miniclaw/phone'),
      (call) async => call.method == 'allowNotifications',
    );
    await start(tester);
    await tap(tester, find.bySemanticsLabel('Einstellungen'));
    await tester.dragUntilVisible(
      find.text('Person speichern'),
      find.byType(ListView),
      const Offset(0, -200),
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Name wie in den Kontakten'),
      ' Anna ',
    );
    await tap(tester, find.text('Person speichern'));
    expect(saved, ['Anna', 'Schatz, Schatzi, Frau, die Hübsche']);
    expect(find.text('Anna darf auf deine Liste schreiben'), findsOneWidget);
  });

  testWidgets('Eigenes Synonym speichern', (tester) async {
    final saved = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('home_widget'),
      (call) async {
        saved.add((call.arguments as Map)['data']);
        return true;
      },
    );
    await start(tester);
    await tap(tester, find.bySemanticsLabel('Einstellungen'));
    await tap(tester, find.text('Befehle und Synonyme'));
    final field = find.widgetWithText(TextField, 'Eigene: Abhaken');
    await tester.dragUntilVisible(
      field,
      find.byType(ListView),
      const Offset(0, -200),
    );
    await tester.enterText(field, 'zack ... weg');
    await tap(tester, find.text('Speichern'));
    expect(saved, ['{"complete":"zack ... weg"}']);
    final outcome = await tester.runAsync(
      () => voice.commands.run('Zack Gym weg', tuesday.at('10:00')),
    );
    expect((outcome! as VoiceDone).message, 'Erledigt: Gym');
  });

  group('Falsch verstanden', () {
    final saved = <Object?>[];

    Future<void> hear(WidgetTester tester, String heard) async {
      saved.clear();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('home_widget'),
        (call) async {
          saved.add((call.arguments as Map)['data']);
          return true;
        },
      );
      await start(tester);
      final outcome = await tester.runAsync(
        () => voice.commands.run(heard, tuesday.at('10:00')),
      );
      voice.onOutcome!(outcome!, heard);
      await settle(tester);
    }

    testWidgets('Rückgängig, merken, richtig ausführen', (tester) async {
      await hear(tester, 'Merk dir Mühl raus');
      expect(find.textContaining('Eingetragen: Mühl raus'), findsOneWidget);
      await tap(tester, find.text('Falsch verstanden'));
      await tester.enterText(find.byType(TextField), 'Merk dir Müll raus');
      await settle(tester);
      expect(find.text('Immer: „Mühl“ heißt „Müll“'), findsOneWidget);
      await tap(tester, find.text('Merken und ausführen'));
      expect(saved, ['[{"heard":"Mühl","meant":"Müll","whole":false}]']);
      expect(voice.commands.correct('Mühl erledigt'), 'Müll erledigt');
      // Die App nimmt beim Ausführen den echten Tag, nicht den aus dem Test.
      final titles = await tester.runAsync(
        () => db.query('entry', columns: ['title'], where: "source = 'voice'"),
      );
      expect([for (final row in titles!) row['title']], ['Müll raus']);
    });

    testWidgets('auch aus dem Formular, dann in der Liste löschen', (
      tester,
    ) async {
      await hear(tester, 'Haa gym ab irgendwas');
      expect(find.text('Neuer Eintrag'), findsOneWidget);
      await tap(tester, find.text('Falsch verstanden'));
      await tap(tester, find.text('Merken und ausführen'));
      expect(find.text('Schreib, was du gemeint hast'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Merk dir Milch kaufen');
      await settle(tester);
      await tap(tester, find.text('Nur für diesen Satz'));
      await tap(tester, find.text('Merken und ausführen'));
      expect(find.textContaining('Eingetragen: Milch kaufen'), findsOneWidget);

      await tap(tester, find.bySemanticsLabel('Einstellungen'));
      await tap(tester, find.text('Glossar öffnen'));
      expect(find.textContaining('(ganzer Satz)'), findsOneWidget);
      await tap(tester, find.byIcon(Icons.delete_outline));
      expect(find.textContaining('(ganzer Satz)'), findsNothing);
      expect(saved.last, '[]');
    });
  });

  testWidgets('Export meldet das Ergebnis', (tester) async {
    await start(tester);
    await tap(tester, find.bySemanticsLabel('Einstellungen'));
    await tester.dragUntilVisible(
      find.text('Datenbank exportieren'),
      find.byType(ListView),
      const Offset(0, -200),
    );
    await tap(tester, find.text('Datenbank exportieren'));
    expect(find.text('Gespeichert'), findsOneWidget);
  });

  testWidgets('Alles löschen, dann Plan einspielen', (tester) async {
    await start(tester);
    await tap(tester, find.bySemanticsLabel('Einstellungen'));
    Future<void> press(String label) async {
      await tester.dragUntilVisible(
        find.text(label),
        find.byType(ListView),
        const Offset(0, -200),
      );
      await tap(tester, find.text(label));
    }

    await press('Alle Einträge löschen');
    await tap(tester, find.text('Abbrechen'));
    expect(await on(tester, tuesday), hasLength(6));
    await press('Alle Einträge löschen');
    await tap(tester, find.text('Alle löschen'));
    expect(await on(tester, tuesday), isEmpty);

    planFile = '[{"title": "Gym", "weekdays": [2]}, {"title": "Kaputt"}]';
    await press('Plan einspielen (JSON)');
    expect(find.textContaining('Eintrag 2 (Kaputt): Genau'), findsOneWidget);
    expect(await on(tester, tuesday), isEmpty);

    planFile = '[{"title": "Gym", "weekdays": [2], "points": 20}]';
    await press('Plan einspielen (JSON)');
    await tap(tester, find.text('Einspielen'));
    expect(find.text('1 Einträge eingespielt'), findsOneWidget);
    expect((await on(tester, tuesday)).single.entry.title, 'Gym');
  });

  testWidgets('Bixby-Taste startet die Spracheingabe', (tester) async {
    await start(tester);
    // Ohne Voice-Server sagt die App wie beim Mikro, was fehlt.
    final hint = find.textContaining('Voice-Server in den Einstellungen');
    expect(hint, findsNothing);
    talkKey = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(hint, findsOneWidget);
    expect(talkKey, isFalse);
  });
}
