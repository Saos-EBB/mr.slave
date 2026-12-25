import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:voice_server/config.dart';
import 'package:voice_server/engines.dart';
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
}
