import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miniclaw/kernel/actions.dart';
import 'package:miniclaw/kernel/database.dart';
import 'package:miniclaw/kernel/day.dart';
import 'package:miniclaw/kernel/entry.dart';
import 'package:miniclaw/kernel/seed.dart';
import 'package:miniclaw/kernel/ui/app.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  final tuesday = Day(2027, 1, 5);
  late Database db;
  late EntryActions actions;

  /// Lässt echte Datenbank-Futures durchlaufen und zeichnet neu.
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
      await actions.seed(
        parseSeed(File('../seed/seed.json').readAsStringSync()),
      );
    });
    addTearDown(() => db.close());
    await tester.pumpWidget(
      MiniclawApp(
        actions: actions,
        onExport: () async => true,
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
    )).firstWhere((o) => o.entry.title == 'Gym').done;

    await tap(tester, find.bySemanticsLabel('Gym erledigt'));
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

  testWidgets('Woche beginnt am Montag und lässt sich blättern', (
    tester,
  ) async {
    await start(tester);
    await tap(tester, find.text('Woche'));
    expect(find.text('Montag, 4.1.'), findsOneWidget);
    await tap(tester, find.byTooltip('Nächste Woche'));
    expect(find.text('Montag, 11.1.'), findsOneWidget);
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

  testWidgets('Export meldet das Ergebnis', (tester) async {
    await start(tester);
    await tap(tester, find.text('Einstellungen'));
    await tap(tester, find.text('Datenbank exportieren'));
    expect(find.text('Gespeichert'), findsOneWidget);
  });
}
