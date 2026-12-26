import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:voice_server/config.dart';
import 'package:voice_server/engines.dart';
import 'package:voice_server/llm.dart';
import 'package:voice_server/server.dart';

void main() {
  late HttpServer server;
  late Uint8List wav;
  final client = HttpClient();

  setUp(() async {
    wav = await testTts('');
    server = await VoiceServer(
      token: 'geheim',
      stt: testStt,
      tts: (text) async => text == 'kaputt' ? throw StateError('x') : wav,
      llm: (instructions, text) async => text == 'aus'
          ? throw const LlmUnavailable('x')
          : '$text|${instructions.split('\n').last}',
    ).start(0);
  });
  tearDown(() => server.close(force: true));
  tearDownAll(() => client.close(force: true));

  Future<(int, List<int>)> send(
    String method,
    String path, {
    String? auth = 'Bearer geheim',
    List<int> body = const [],
  }) async {
    final request = await client.open(method, '127.0.0.1', server.port, path);
    if (auth != null) request.headers.set('authorization', auth);
    request.add(body);
    final response = await request.close();
    return (response.statusCode, await response.expand((c) => c).toList());
  }

  Future<int> tts(String body) async =>
      (await send('POST', '/tts', body: utf8.encode(body))).$1;

  test('ohne oder mit falschem Token: 401', () async {
    expect((await send('GET', '/health', auth: null)).$1, 401);
    expect((await send('POST', '/stt', auth: 'Bearer falsch')).$1, 401);
  });

  test('health und unbekannter Pfad', () async {
    expect((await send('GET', '/health')).$1, 200);
    expect((await send('GET', '/x')).$1, 404);
  });

  test('stt: WAV rein, Text raus', () async {
    final (status, body) = await send('POST', '/stt', body: wav);
    expect(status, 200);
    expect(jsonDecode(utf8.decode(body)), {
      'text': 'morgen um 8 Müll rausbringen',
    });
    expect((await send('POST', '/stt', body: [1, 2, 3])).$1, 400);
  });

  test('stt: Sprachnachricht als Ogg Opus', () async {
    final result = await Process.run('ffmpeg', [
      ...['-v', 'error', '-f', 'lavfi', '-i', 'sine=duration=1'],
      ...['-c:a', 'libopus', '-f', 'ogg', 'pipe:1'],
    ], stdoutEncoding: null);
    final ogg = result.stdout as List<int>;
    final (status, body) = await send('POST', '/stt', body: ogg);
    expect(status, 200);
    expect(jsonDecode(utf8.decode(body)), {
      'text': 'morgen um 8 Müll rausbringen',
    });
    expect((await send('POST', '/stt', body: [...ogg.take(60)])).$1, 500);
  });

  test('tts: Text rein, WAV raus', () async {
    final (status, body) = await send(
      'POST',
      '/tts',
      body: utf8.encode('{"text":"Hallo"}'),
    );
    expect(status, 200);
    expect(body, wav);
    expect(await tts('{"text":" "}'), 400);
    expect(await tts('kein json'), 400);
    expect(await tts('{"text":"kaputt"}'), 500);
    expect(await tts('{"text":"${'a' * 20000}"}'), 413);
  });

  test('ask: Frage und Termine rein, Antwort raus', () async {
    Future<(int, Object?)> ask(String body) async {
      final (status, bytes) = await send(
        'POST',
        '/ask',
        body: utf8.encode(body),
      );
      return (status, (jsonDecode(utf8.decode(bytes)) as Map)['text']);
    }

    expect(await ask('{"text":"Wie spät?","context":"23 Uhr"}'), (
      200,
      'Wie spät?|23 Uhr',
    ));
    expect((await ask('{"context":"23 Uhr"}')).$1, 400);
    expect((await ask('[]')).$1, 400);
    expect((await ask('{"text":"aus"}')).$1, 503);
  });

  test('summary: Nachrichten rein, Zusammenfassung raus', () async {
    final (status, body) = await send(
      'POST',
      '/summary',
      body: utf8.encode('{"text":"Mama: Hallo"}'),
    );
    expect(status, 200);
    expect(
      (jsonDecode(utf8.decode(body)) as Map)['text'],
      'Mama: Hallo|${summaryInstructions.split('\n').last}',
    );
    expect((await send('POST', '/summary')).$1, 400);
  });

  test('summary: erfundene Absender fallen weg', () {
    const messages = 'Gmail, Zalando: Rabatt\nWhatsApp, Mama: Hallo';
    String clean(String summary) => dropUnknownSenders(summary, messages);
    expect(
      clean('Mama grüßt. Unwichtig: Zalando, LinkedIn.'),
      'Mama grüßt. Unwichtig: Zalando.',
    );
    expect(clean('Mama grüßt. Unwichtig: keine.'), 'Mama grüßt.');
    expect(clean('Mama grüßt.'), 'Mama grüßt.');
  });

  test(
    'tasks: eine Zeile pro Aufgabe, erfundene Absender fallen weg',
    () async {
      const messages =
          'WhatsApp 26.12. 14:05, Anna: Hol bitte um 17:30 Milch\n'
          'Mail 26.12. 14:06, Wien Energie: Rechnung';
      expect(
        parseTasks(
          '- Anna: um 17:30 Milch holen\nOma: anrufen\n\n'
          '2. Wien Energie: Rechnung zahlen\nkeine',
          messages,
        ),
        ['Anna: um 17:30 Milch holen', 'Wien Energie: Rechnung zahlen'],
      );
      expect(parseTasks('keine', messages), isEmpty);
      final (status, body) = await send(
        'POST',
        '/tasks',
        body: utf8.encode('{"text":"Mama: Hallo"}'),
      );
      expect(status, 200);
      expect((jsonDecode(utf8.decode(body)) as Map)['tasks'], isList);
    },
  );

  test('localLlm: nur dieser Rechner, Antwort ohne Markdown', () async {
    expect(
      () => localLlm(Uri.parse('http://10.0.0.2:1')),
      throwsFormatException,
    );
    expect(
      () => localLlm(Uri.parse('https://example.com')),
      throwsFormatException,
    );

    final fake = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => fake.close(force: true));
    late Map<String, Object?> sent;
    fake.listen((request) async {
      sent = jsonDecode(
        await utf8.decoder.bind(request).join(),
      ) as Map<String, Object?>;
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'choices': [
            {
              'message': {'content': ' **Grün** und blau.\n'},
            },
          ],
        }),
      );
      await request.response.close();
    });
    final llm = localLlm(Uri.parse('http://127.0.0.1:${fake.port}'));
    expect(await llm('Heute ist Freitag.', 'Welche Farbe?'), 'Grün und blau.');
    final messages = sent['messages']! as List;
    expect(messages.first['content'], 'Heute ist Freitag.');
    expect(messages.last, {'role': 'user', 'content': 'Welche Farbe?'});

    await fake.close(force: true);
    await expectLater(llm('', 'x'), throwsA(isA<LlmUnavailable>()));
  });

  test('Config: fehlende Dateien nur im Test-Modus erlaubt', () {
    expect(() => Config({}), throwsFormatException);
    expect(() => Config({'VOICE_TOKEN': 't'}), throwsFormatException);
    expect(Config({'VOICE_TOKEN': 't', 'VOICE_TEST': '1'}).port, 8095);
    expect(
      () => Config({
        'VOICE_TOKEN': 't',
        'VOICE_TEST': '1',
        'PIPER_BIN': '/gibt/es/nicht',
      }),
      throwsFormatException,
    );
    expect(parseEnv('# x\nA = b=c \n\n'), {'A': 'b=c'});
  });

  test('Programm schlägt fehl: Fehler statt leerem Text', () async {
    await expectLater(
      whisper(binary: '/bin/false', model: 'x')(wav),
      throwsA(isA<ProcessException>()),
    );
  });

  test('Piper läuft weiter und startet nach einem Absturz neu', () async {
    final dir = await Directory.systemTemp.createTemp('piper-test-');
    addTearDown(() => dir.delete(recursive: true));
    // Schreibt seine Prozessnummer statt Ton, "kaputt" beendet ihn.
    final fake = File('${dir.path}/piper');
    await fake.writeAsString(r'''
#!/bin/bash
while read -r line; do
  [ "$line" = kaputt ] && exit 1
  n=$((n + 1))
  printf '%s %s' "$$" "$line" > "$4/$n.wav"
  echo "INFO:x:Wrote $4/$n.wav" >&2
done
''');
    await Process.run('chmod', ['+x', fake.path]);
    final tts = piper(binary: fake.path, voice: 'x');
    Future<(String, String)> speak(String text) async {
      final [pid, said] = utf8.decode(await tts(text)).split(' ');
      return (pid, said);
    }

    final both = await Future.wait([speak('eins'), speak('zwei')]);
    expect([for (final (_, said) in both) said], ['eins', 'zwei']);
    expect(both.first.$1, both.last.$1);
    await expectLater(tts('kaputt'), throwsA(isA<ProcessException>()));
    final (pid, said) = await speak('drei');
    expect(said, 'drei');
    expect(pid, isNot(both.first.$1));
  });
}
