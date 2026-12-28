import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miniclaw/kernel/remote/confirm_page.dart';
import 'package:miniclaw/kernel/remote/desktop_link.dart';
import 'package:miniclaw/kernel/remote/remote_phone.dart';
import 'package:miniclaw/kernel/partner.dart';
import 'package:miniclaw/kernel/ui/command_line.dart';
import 'package:miniclaw/kernel/ui/theme.dart';
import 'package:miniclaw/kernel/device/phone.dart';
import 'package:miniclaw/kernel/plugin/plugin.dart';
import 'package:miniclaw/plugins/messages/messages_plugin.dart';
import 'package:miniclaw/plugins/phone/phone_plugin.dart';

/// Antwortet, wie es der Test vorgibt, und merkt sich die Befehle.
class _Link extends DesktopLink {
  _Link()
    : super(
        send: (_, _) async => const {},
        outboxFile: File('/gibt/es/nicht'),
        onState: (_) async {},
      );

  final calls = <String>[];
  final cancelled = <String>[];
  Completer<Object?> answer = Completer();
  void Function(String id, String status)? status;

  @override
  Future<Object?> call(
    String op,
    Map<String, Object?> args, {
    void Function(String id, String status)? onStatus,
  }) {
    if (args['method'] == 'contacts') {
      return Future.value([
        {'name': 'Mama', 'number': '+43664123'},
      ]);
    }
    calls.add('$op ${args['name']} ${args['number']} ${args['text']}');
    status = onStatus;
    return answer.future;
  }

  @override
  Future<void> cancel(String id) async => cancelled.add(id);
}

void main() {
  Future<String?> Function() open(WidgetTester tester, Widget page) {
    String? result;
    return () async {
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await Navigator.push<String>(
                context,
                MaterialPageRoute(builder: (_) => page),
              ),
              child: const Text('auf'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('auf'));
      await tester.pumpAndSettle();
      return result;
    };
  }

  Future<Widget?> pageFor(MiniclawPlugin plugin, String sentence) async {
    for (final pattern in plugin.voicePatterns) {
      final match = pattern.pattern.firstMatch(sentence);
      if (match == null) continue;
      // Diese Befehle brauchen keinen Kontext.
      final reply = await pattern.run(match, _NoContext());
      if (reply != null) return reply.page;
    }
    return null;
  }

  test('Schreiben und Anrufen öffnen am Desktop die Seite zum OK', () async {
    final link = _Link();
    final phone = RemotePhone(link);
    final partner = Partner();
    final write = await pageFor(
      MessagesPlugin(
        phone: phone,
        partner: partner,
        transcribe: (_) async => '',
      ),
      'schreib Mama ich komme um 8',
    );
    expect((write! as ConfirmPage).text, 'Ich komme um 8');
    expect((write as ConfirmPage).number, '43664123');
    final call = await pageFor(
      PhonePlugin(phone: phone, partner: partner),
      'ruf Mama an',
    );
    expect((call! as ConfirmPage).text, isNull);
    // Vor dem OK geht nichts raus.
    expect(link.calls, isEmpty);
  });

  testWidgets('Senden erst nach dem OK, mit dem geänderten Text', (
    tester,
  ) async {
    final link = _Link();
    await open(
      tester,
      ConfirmPage.message(link: link, name: 'Mama', number: '43', text: 'Hi'),
    )();
    expect(link.calls, isEmpty);
    await tester.enterText(find.byType(TextField), 'Hallo');
    await tester.tap(find.text('Jetzt senden'));
    await tester.pump();
    expect(link.calls, ['whatsApp Mama 43 Hallo']);
    link.answer.complete(null);
    await tester.pumpAndSettle();
    expect(find.text('auf'), findsOneWidget);
  });

  testWidgets('Handy gesperrt: Hinweis, Abbrechen, dann nochmal', (
    tester,
  ) async {
    final link = _Link();
    await open(
      tester,
      ConfirmPage.message(link: link, name: 'Mama', number: '43', text: 'Hi'),
    )();
    await tester.tap(find.text('Jetzt senden'));
    await tester.pump();
    link.status!('7', 'waiting');
    await tester.pump();
    expect(find.textContaining('gesperrt'), findsOneWidget);
    await tester.tap(find.text('Abbrechen'));
    expect(link.cancelled, ['7']);
    link.status!('7', 'sending');
    await tester.pump();
    expect(find.text('Abbrechen'), findsNothing);
  });

  testWidgets('Befehl tippen, Enter schickt ihn ab', (tester) async {
    final sent = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme,
        home: Scaffold(
          body: CommandLine(
            link: _Link(),
            busy: false,
            onSubmit: (text) async => sent.add(text),
          ),
        ),
      ),
    );
    expect(find.text('Handy nicht erreichbar'), findsOneWidget);
    await tester.enterText(find.byType(TextField), ' ruf Mama an ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(sent, ['ruf Mama an']);
  });

  test('Nachricht übersteht den Weg als JSON', () {
    final PhoneMessage message = (
      app: MessageApp.whatsApp,
      sender: 'Mama',
      text: 'Hallo',
      time: DateTime.fromMillisecondsSinceEpoch(5),
      isNew: true,
    );
    expect(phoneMessageFromRow(phoneMessageToRow(message)), message);
  });
}

class _NoContext implements PluginContext {
  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
