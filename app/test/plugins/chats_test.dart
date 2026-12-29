import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miniclaw/kernel/device/phone.dart';
import 'package:miniclaw/kernel/remote/desktop_link.dart';
import 'package:miniclaw/kernel/remote/remote_phone.dart';
import 'package:miniclaw/kernel/ui/theme.dart';
import 'package:miniclaw/kernel/voice/voice.dart';
import 'package:miniclaw/plugins/chats/chat_board.dart';
import 'package:miniclaw/plugins/chats/chats_tab.dart';
import 'package:miniclaw/plugins/messages/chat_feed.dart';
import 'package:miniclaw/plugins/messages/voice_notes.dart';

final _time = DateTime(2027, 1, 5, 12).millisecondsSinceEpoch;

class _Phone extends Phone {
  List<Object?>? rows = [];
  @override
  Future<Object?> invoke(String method, [Map<String, Object?>? args]) async =>
      method == 'recentMessages' ? rows : null;
}

class _Notes extends VoiceNotes {
  _Notes() : super(phone: const Phone(), transcribe: (_) async => '');

  /// Beim ersten Mal ist die Datei noch nicht da.
  final answers = [
    'Sprachnachricht. Die Datei ist noch nicht da',
    'Sprachnachricht: Bis gleich',
  ];

  @override
  Future<List<PhoneMessage>> writeOut(
    List<PhoneMessage> messages,
    List<PhoneMessage> all,
  ) async => [
    (
      app: messages.single.app,
      sender: messages.single.sender,
      text: answers.removeAt(0),
      time: messages.single.time,
      isNew: true,
    ),
  ];
}

class _Link extends DesktopLink {
  _Link()
    : super(
        send: (_, _) async => const {},
        outboxFile: File('/gibt/es/nicht'),
        onState: (_) async {},
      );
  final calls = <Map<String, Object?>>[];

  @override
  Future<Object?> call(
    String op,
    Map<String, Object?> args, {
    void Function(String id, String status)? onStatus,
  }) async {
    if (args['method'] == 'contacts') {
      return [
        {'name': 'Anna', 'number': '+43664123'},
        {'name': 'Annalena', 'number': '+43664999'},
      ];
    }
    calls.add({'op': op, ...args});
    return null;
  }
}

Map<String, Object?> _chat(
  String title, {
  bool group = false,
  List<Object?> messages = const [],
}) => {
  'title': title,
  'chat': title,
  'group': group,
  'summary': 'Kurz zu $title',
  'busy': false,
  'messages': messages,
};

Map<String, Object?> _line(String text, {String? spoken, String? short}) => {
  'sender': 'Anna',
  'text': text,
  'time': _time,
  'voice': spoken != null,
  'spoken': spoken,
  'short': short,
};

void main() {
  Map<String, Object?> row(String app, String text) => {
    'app': app,
    'sender': 'Anna',
    'text': text,
    'time': _time,
    'new': true,
  };

  test('schickt nur WhatsApp und holt den Ton später nach', () async {
    final voice = row('com.whatsapp', '🎤 Sprachnachricht (0:04)');
    final phone = _Phone()
      ..rows = [voice, row('com.google.android.gm', 'Rechnung')];
    final sent = <String>[];
    final done = Completer<void>();
    final feed = ChatFeed(
      phone: phone,
      notes: _Notes(),
      retries: const [Duration(milliseconds: 5)],
      send: (path, body) async {
        sent.add('$path $body');
        if (path == 'voice') done.complete();
        return {
          'voices': [voice],
        };
      },
    );
    await feed.sync();
    await done.future.timeout(const Duration(seconds: 2));
    expect(sent.map((s) => s.split(' ').first), ['push', 'push', 'voice']);
    expect(sent.join(), isNot(contains('Rechnung')));
    expect(sent.last, contains('text: Bis gleich'));
  });

  test('Laptop aus: kein Fehler', () async {
    final feed = ChatFeed(
      phone: _Phone()..rows = [row('com.whatsapp', 'Hallo')],
      notes: _Notes(),
      send: (_, _) => throw const VoiceException('nicht erreichbar'),
    );
    await feed.sync();
  });

  Future<_Link> open(
    WidgetTester tester,
    List<Object?> chats, {
    List<String> problems = const [],
  }) async {
    var first = true;
    final board = ChatBoard((_) {
      if (!first) return Completer<Map<String, Object?>>().future;
      first = false;
      return Future.value({
        'revision': 1,
        'problems': problems,
        'chats': chats,
      });
    });
    addTearDown(board.dispose);
    unawaited(board.run());
    final link = _Link();
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme,
        home: Scaffold(
          body: ChatsTab(board: board, phone: RemotePhone(link)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return link;
  }

  testWidgets('zeigt Zusammenfassung, Text und lange Sprachnachricht', (
    tester,
  ) async {
    await open(
      tester,
      [
        _chat(
          'Anna',
          messages: [
            _line('Hallo'),
            _line('🎤 (0:45)', spoken: 'Der ganze Text', short: 'Kurzfassung'),
          ],
        ),
        _chat('Familie', group: true),
      ],
      problems: ['Farbe: rot'],
    );
    expect(find.text('Kurz zu Anna'), findsOneWidget);
    expect(find.text('Hallo'), findsOneWidget);
    expect(find.text('🎤 Kurzfassung'), findsOneWidget);
    expect(find.text('Farbe: rot'), findsOneWidget);
    expect(find.text('Der ganze Text'), findsNothing);
    await tester.tap(find.text('Ganzer Text'));
    await tester.pumpAndSettle();
    expect(find.text('Der ganze Text'), findsOneWidget);
    await tester.tap(find.text('Familie'));
    await tester.pumpAndSettle();
    expect(find.text('Kurz zu Familie'), findsOneWidget);
    expect(find.text('Hallo'), findsNothing);
  });

  for (final group in [false, true]) {
    testWidgets('antwortet erst nach dem OK, Gruppe: $group', (tester) async {
      final link = await open(tester, [
        _chat('Anna', group: group, messages: [_line('Hallo')]),
      ]);
      await tester.tap(find.text('Antworten'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Ja');
      expect(link.calls, isEmpty);
      await tester.tap(find.text('Jetzt senden'));
      await tester.pumpAndSettle();
      expect(link.calls.single, {
        'op': 'whatsApp',
        'name': 'Anna',
        'number': group ? '' : '43664123',
        'text': 'Ja',
        if (group) 'group': true,
      });
    });
  }

  testWidgets('ohne genauen Kontakt geht nichts raus', (tester) async {
    final link = await open(tester, [
      _chat('Ann', messages: [_line('Hallo')]),
    ]);
    await tester.tap(find.text('Antworten'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Kein Kontakt'), findsOneWidget);
    expect(link.calls, isEmpty);
  });
}
