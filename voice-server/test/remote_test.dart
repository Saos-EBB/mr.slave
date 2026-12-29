import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:voice_server/engines.dart';
import 'package:voice_server/remote.dart';
import 'package:voice_server/server.dart';

void main() {
  late Remote remote;
  setUp(() => remote = Remote(wait: const Duration(milliseconds: 200)));

  const minute = Duration(minutes: 1);

  test('Befehl geht hin, Ergebnis kommt zurück', () async {
    remote.send('a', 'x', {'n': 1}, minute);
    final command = await remote.next({});
    expect(command?.id, 'a');
    final result = remote.result('a', 'taken');
    expect(remote.update('a', RemoteStatus.done, result: 5), isTrue);
    expect((await result)?.toJson(), {
      'status': 'done',
      'result': 5,
      'error': null,
    });
  });

  test('dieselbe ID zählt nur einmal', () async {
    remote.send('a', 'x', null, minute);
    remote.send('a', 'x', null, minute);
    expect((await remote.next({}))?.id, 'a');
    expect(await remote.next({'a'}), isNull);
  });

  test('Handy weg: läuft ab und geht später nicht mehr raus', () async {
    remote.send('a', 'x', null, Duration.zero);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final command = await remote.result('a', 'queued');
    expect(command?.status, RemoteStatus.failed);
    expect(await remote.next({}), isNull);
  });

  test('Abbrechen geht beim Warten, aber nicht mehr beim Senden', () async {
    remote.send('a', 'x', null, minute);
    await remote.next({});
    remote.update('a', RemoteStatus.waiting);
    expect(remote.cancel('a')?.status, RemoteStatus.cancelled);
    expect(remote.update('a', RemoteStatus.sending), isFalse);

    remote.send('b', 'x', null, minute);
    await remote.next({});
    expect(remote.update('b', RemoteStatus.sending), isTrue);
    expect(remote.cancel('b')?.status, RemoteStatus.sending);
  });

  test('Neustart am Handy: Senden wird nie wiederholt', () async {
    remote.send('nachricht', 'x', null, minute);
    await remote.next({});
    remote.update('nachricht', RemoteStatus.sending);
    remote.send('eintrag', 'y', null, null);
    await remote.next({'nachricht'});

    // Das Handy kennt keinen von beiden mehr.
    expect((await remote.next({}))?.id, 'eintrag');
    final lost = await remote.result('nachricht', null);
    expect(lost?.status, RemoteStatus.failed);
    expect(lost?.error, contains('nachsehen'));
  });

  test('Stand: nur wenn er neu ist', () async {
    expect(await remote.pull(null), {'online': false});
    remote.push({'n': 1});
    final first = await remote.pull(null);
    expect(first['state'], {'n': 1});
    expect(first['online'], isTrue);
    final known = first['revision']! as int;
    expect((await remote.pull(known)).containsKey('state'), isFalse);
  });

  test('über HTTP', () async {
    final server = await VoiceServer(
      token: 'geheim',
      stt: testStt,
      tts: testTts,
      remote: remote,
    ).start(0);
    addTearDown(() => server.close(force: true));
    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    Future<(int, Object?)> post(
      String path,
      Object body, {
      String? token,
    }) async {
      final request = await client.post('127.0.0.1', server.port, path);
      request.headers.set('authorization', 'Bearer ${token ?? 'geheim'}');
      request.write(jsonEncode(body));
      final response = await request.close();
      final text = await utf8.decodeStream(response);
      return (response.statusCode, jsonDecode(text));
    }

    expect((await post('/remote/send', const {}, token: 'x')).$1, 401);
    expect((await post('/remote/send', const {})).$1, 400);
    expect((await post('/remote/nix', const {})).$1, 404);
    await post('/remote/send', {
      'id': 'a',
      'op': 'x',
      'args': [1],
      'ttl': 60,
    });
    expect((await post('/remote/next', {'active': <String>[]})).$2, {
      'hasState': false,
      'command': {
        'id': 'a',
        'op': 'x',
        'args': [1],
      },
    });
    await post('/remote/update', {'id': 'a', 'status': 'done', 'result': 'ok'});
    final (_, result) = await post('/remote/result', {'id': 'a'});
    expect((result! as Map)['result'], 'ok');
    expect((await post('/remote/result', {'id': 'weg'})).$2, {
      'status': 'gone',
    });
  });
}
