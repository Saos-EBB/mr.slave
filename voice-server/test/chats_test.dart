import 'dart:io';

import 'package:test/test.dart';
import 'package:voice_server/chat_rules.dart';
import 'package:voice_server/chats.dart';
import 'package:voice_server/llm.dart';

const _rules = '''
<!-- Zeigen: sofort
# Beispiel -->
# Alle
- Mein Name: Kevin, Kev
- Aufheben: 90 Tage

## Frau
- Chat: Anna ❤
- Zeigen: sofort
- Wichtig: Einkauf

## Familie
- Chat: Die Familie
- Zeigen: am Abend zusammenfassen
- Aufheben: 2 Tage

## Arbeit
- Chat: Millacode
- Zeigen: sofort, wenn mein Name fällt, sonst um 18:30 zusammenfassen
- Sprachnachrichten: ganzer Text
''';

void main() {
  late Directory folder;
  late File rules;
  late DateTime now;
  late List<String> notices;
  late List<String> asked;
  var down = false;

  Future<Chats> open() => Chats.open(
    rules: rules,
    folder: Directory('${folder.path}/chats'),
    notify: (title, text, {replaces}) async {
      notices.add('${replaces ?? '-'} $title | $text');
      return notices.length;
    },
    llm: (instructions, text) async {
      if (down) throw const LlmUnavailable('aus');
      asked.add('$instructions\n###\n$text');
      return 'KURZ';
    },
    now: () => now,
    wait: Duration.zero,
  );

  setUp(() {
    folder = Directory.systemTemp.createTempSync('chats');
    rules = File('${folder.path}/chats.md')..writeAsStringSync(_rules);
    now = DateTime(2027, 1, 5, 12);
    notices = [];
    asked = [];
    down = false;
  });
  tearDown(() => folder.deleteSync(recursive: true));

  Map<String, Object?> row(
    String sender,
    String text, {
    int ago = 0,
    String app = 'com.whatsapp',
  }) => {
    'app': app,
    'sender': sender,
    'text': text,
    'time': now.subtract(Duration(minutes: ago)).millisecondsSinceEpoch,
    'new': true,
  };

  /// Wartet auf das, was im Hintergrund läuft.
  Future<void> until(bool Function() ready) async {
    for (var i = 0; i < 500 && !ready(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(ready(), isTrue);
  }

  group('chats.md', () {
    test('versteht die Regeln', () {
      final parsed = ChatRules.parse(_rules);
      expect(parsed.problems, isEmpty);
      final [frau, familie, arbeit] = parsed.rules;
      expect((frau.alert, frau.digest), (Alert.always, null));
      expect(frau.voice, const Duration(seconds: 20));
      expect((familie.alert, familie.digest), (Alert.never, 20 * 60));
      expect(familie.keep, const Duration(days: 2));
      expect((arbeit.alert, arbeit.digest), (Alert.mention, 18 * 60 + 30));
      expect(arbeit.voice, isNull);
    });

    test('sagt, was es nicht versteht', () {
      final parsed = ChatRules.parse('''
## A
- Chat: <Name wie in WhatsApp>
## B
- Zeigen: irgendwann
- Farbe: rot
- Aufheben: ewig
''');
      expect(parsed.rules.single.title, 'B');
      expect(parsed.rules.single.alert, Alert.never);
      expect(parsed.problems, hasLength(4));
    });

    test('die Vorlage passt', () {
      final text = File('chats.example.md').readAsStringSync();
      expect(ChatRules.parse(text).problems, hasLength(3));
      final filled = text.replaceAllMapped(
        RegExp('- Chat: <.*>'),
        (m) => '- Chat: Chat${m.start}',
      );
      final parsed = ChatRules.parse(filled);
      expect(parsed.problems, isEmpty);
      expect(
        [for (final r in parsed.rules) (r.alert, r.digest)],
        [(Alert.always, null), (Alert.never, 1200), (Alert.mention, 1200)],
      );
    });

    test('der Name muss genau passen', () {
      final rule = ChatRules.parse('## <3').rules.single;
      expect(rule.matches('<3'), isTrue);
      final anna = ChatRules.parse('## Anna').rules.single;
      expect(anna.matches('Anna ❤'), isTrue);
      expect(anna.matches('Annalena'), isFalse);
      expect(anna.matches('~Anna'), isFalse);
    });
  });

  test('speichert nur, was in der Datei steht', () async {
    final chats = await open();
    await chats.push([
      row('Anna ❤', 'Hallo'),
      row('Fremder', 'geheim'),
      row('Anna ❤', 'sms', app: 'com.samsung.android.messaging'),
      row('Oma (Gruppe Die Familie)', 'Essen'),
    ]);
    final saved = File('${folder.path}/chats/chats.json').readAsStringSync();
    expect(saved, contains('Hallo'));
    expect(saved, contains('Essen'));
    expect(saved, isNot(contains('geheim')));
    expect(saved, isNot(contains('sms')));
    final again = await (await open()).pull(null);
    final list = again['chats']! as List;
    expect((list[0] as Map)['messages'], hasLength(1));
    expect((list[1] as Map)['group'], isTrue);
  });

  test('meldet sofort, bei Namen oder gar nicht, und nie doppelt', () async {
    final chats = await open();
    final rows = [
      row('Anna ❤', 'Kommst du?'),
      row('Max (Gruppe Millacode)', 'Kevins Auto'),
      row('Max (Gruppe Millacode)', 'kevin, schau mal'),
      row('Oma (Gruppe Die Familie)', 'Hallo'),
    ];
    await chats.push(rows);
    await chats.push(rows);
    expect(notices, [
      '- Frau | Kommst du?',
      '- Arbeit: Max | kevin, schau mal',
    ]);
  });

  test('Sprachnachricht: lang zusammengefasst, kurz ganz', () async {
    final chats = await open();
    final long = row('Anna ❤', '🎤 Sprachnachricht (0:45)', ago: 1);
    final short = row('Anna ❤', '🎤 Sprachnachricht (0:05)');
    expect(await chats.push([long, short]), [long, short]);
    expect(await chats.addVoice(long, 'Bring bitte Milch mit'), isTrue);
    expect(await chats.addVoice(short, 'Bis gleich'), isTrue);
    await chats.pull(null);
    await until(() => notices.length >= 4);
    expect(
      notices.skip(2),
      unorderedEquals(['1 Frau | 🎤 KURZ', '2 Frau | 🎤 Bis gleich']),
    );
    expect(asked.where((a) => a.startsWith(voiceInstructions)), hasLength(1));
    expect(await chats.push([long, short]), isEmpty);
    expect(await chats.addVoice(row('Fremder', '🎤'), 'x'), isFalse);
  });

  test('ohne Modell bleibt der ganze Text', () async {
    down = true;
    final chats = await open();
    final voice = row('Anna ❤', '🎤 Sprachnachricht (0:45)');
    await chats.push([voice]);
    await chats.addVoice(voice, 'Bring Milch');
    await until(() => notices.length >= 2);
    expect(notices.last, '1 Frau | 🎤 Bring Milch');
  });

  test('Zusammenfassung am Abend, einmal, auch nach einer Pause', () async {
    var chats = await open();
    await chats.tick();
    await chats.push([row('Oma (Gruppe Die Familie)', 'Sonntag Essen?')]);
    now = DateTime(2027, 1, 5, 19, 59);
    await chats.tick();
    expect(notices, isEmpty);
    // Der Laptop war um 20 Uhr aus.
    now = DateTime(2027, 1, 6, 8);
    chats = await open();
    await chats.tick();
    await chats.tick();
    expect(notices, ['- Familie: eine neue Nachricht | KURZ']);
    now = DateTime(2027, 1, 6, 20, 1);
    await chats.tick();
    expect(notices, hasLength(1));
    // Geschrieben vor der Zusammenfassung, angekommen danach.
    await chats.push([row('Oma (Gruppe Die Familie)', 'Spät', ago: 30)]);
    now = DateTime(2027, 1, 7, 20, 1);
    await chats.tick();
    expect(notices.skip(1), ['- Familie: eine neue Nachricht | KURZ']);
  });

  test('Zusammenfassung im Tab mit dem Hinweis aus der Datei', () async {
    final chats = await open();
    await chats.push([row('Anna ❤', 'Brauchen Milch')]);
    final first = await chats.pull(null);
    expect(((first['chats']! as List).first as Map)['busy'], isTrue);
    await until(() => asked.isNotEmpty);
    late Map<String, Object?> next;
    do {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      next = await chats.pull(null);
    } while (((next['chats']! as List).first as Map)['summary'] == null);
    expect(((next['chats']! as List).first as Map)['summary'], 'KURZ');
    expect(asked.single, contains('Besonders wichtig ist ihm: Einkauf'));
    // Nichts Neues, also fragt es auch nicht noch einmal.
    final same = await chats.pull(next['revision']! as int);
    expect(same.containsKey('chats'), isFalse);
    expect(asked, hasLength(1));
  });

  test('Altes fällt nach der Frist weg', () async {
    final chats = await open();
    await chats.push([
      row('Oma (Gruppe Die Familie)', 'alt'),
      row('Anna ❤', 'bleibt'),
    ]);
    now = now.add(const Duration(days: 3));
    await chats.tick();
    final saved = File('${folder.path}/chats/chats.json').readAsStringSync();
    expect(saved, isNot(contains('"alt"')));
    expect(saved, contains('bleibt'));
  });

  test('eine Änderung an der Datei gilt ohne Neustart', () async {
    final chats = await open();
    final first = await chats.pull(null);
    rules
      ..writeAsStringSync('## Bob')
      ..setLastModifiedSync(DateTime(2030));
    final next = await chats.pull(first['revision']! as int);
    expect(((next['chats']! as List).single as Map)['title'], 'Bob');
  });
}
