import 'dart:io';

import 'package:test/test.dart';
import 'package:voice_server/server.dart';

void main() {
  late HttpServer server;
  final client = HttpClient();

  setUp(() async => server = await VoiceServer(token: 'geheim').start(0));
  tearDown(() => server.close(force: true));
  tearDownAll(() => client.close(force: true));

  Future<int> status(String? auth) async {
    final request = await client.get('127.0.0.1', server.port, '/x');
    if (auth != null) request.headers.set('authorization', auth);
    final response = await request.close();
    await response.drain<void>();
    return response.statusCode;
  }

  test('ohne oder mit falschem Token: 401', () async {
    expect(await status(null), 401);
    expect(await status('Bearer falsch'), 401);
  });

  test('richtiger Token, unbekannter Pfad: 404', () async {
    expect(await status('Bearer geheim'), 404);
  });

  test('leerer Token ist verboten', () {
    expect(() => VoiceServer(token: ''), throwsArgumentError);
  });
}
