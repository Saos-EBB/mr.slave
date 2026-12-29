import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:voice_server/commands.dart';
import 'package:voice_server/engines.dart';
import 'package:voice_server/jobs.dart';
import 'package:voice_server/server.dart';

/// Spielt Claude Code: tut, was im Auftrag steht.
const _fakeClaude = r'''
#!/bin/bash
text=$(cat)
case "$text" in
  datei) echo neu > neu.txt; git add neu.txt
    git -c user.name=t -c user.email=t@t commit -qm neu ;;
  offen) echo neu > offen.txt ;;
  warte) sleep 30 ;;
  kaputt) echo Absturz >&2; exit 1 ;;
esac
printf '{"is_error":false,"result":"%s in %s"}' "$text" "$(basename "$PWD")"
''';

LaptopCommand _bash(String name, String script, {String project = 'app'}) =>
    LaptopCommand(
      name: name,
      project: project,
      run: ['bash', '-c', script],
      show: RegExp('^Gesamt'),
    );

final _commands = [
  _bash(
    'Scrape',
    r'echo Start; echo treffer >> daten.txt; echo "Gesamt: 5 neu"',
  ),
  _bash('Kaputt', 'echo Grund >&2; exit 3'),
  // Das Kind überlebt, wenn nur der erste Prozess beendet wird.
  _bash('Lang', r'sleep 30 & echo $! > kind.txt; wait'),
  _bash('Hintergrund', 'sleep 5 & echo "Gesamt: da"'),
  _bash('Fremd', 'true', project: '../dev/app'),
];

void main() {
  late Directory dir;
  late Directory repo;
  late Jobs jobs;

  Future<String> git(List<String> args) async {
    final result = await Process.run('git', ['-C', repo.path, ...args]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    return (result.stdout as String).trim();
  }

  Future<Jobs> open({Duration timeout = const Duration(minutes: 1)}) =>
      Jobs.open(
        claude: '${dir.path}/claude',
        root: Directory('${dir.path}/dev'),
        store: Directory('${dir.path}/jobs'),
        timeout: timeout,
        commands: _commands,
      );

  Future<Job> finished(Job job) async {
    while (job.state == JobState.queued ||
        job.state == JobState.running ||
        // Aufgeräumt wird erst danach.
        jobs.isBusy) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    return job;
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jobs-test-');
    addTearDown(() => dir.delete(recursive: true));
    repo = await Directory('${dir.path}/dev/app').create(recursive: true);
    await Directory('${dir.path}/dev/kein-git').create();
    await git(['init', '-q', '-b', 'main']);
    await git([
      ...['-c', 'user.name=t', '-c', 'user.email=t@t'],
      ...['commit', '-q', '--allow-empty', '-m', 'start'],
    ]);
    final fake = File('${dir.path}/claude');
    await fake.writeAsString(_fakeClaude);
    await Process.run('chmod', ['+x', fake.path]);
    jobs = await open();
  });

  test('nur Git-Projekte aus dem Ordner', () async {
    expect(await jobs.projects(), ['app']);
    for (final project in ['kein-git', '../dev/app', '']) {
      expect(await jobs.add(project, 'x'), isNull);
    }
    expect(jobs.all, isEmpty);
  });

  test('Änderungen liegen auf einem eigenen Zweig', () async {
    await File('${repo.path}/meins.txt').writeAsString('unfertig');
    final job = await finished((await jobs.add('app', 'datei'))!);
    expect(job.state, JobState.done);
    expect(job.result, 'datei in app-${job.id}');
    expect(job.branch, 'miniclaw/${job.id}');
    expect(await git(['log', '-1', '--format=%s', job.branch!]), 'neu');
    // Das Projekt selbst ist unberührt.
    expect(await git(['log', '-1', '--format=%s']), 'start');
    expect(await git(['status', '--porcelain']), '?? meins.txt');
  });

  test('ohne Änderungen bleibt nichts liegen, Offenes schon', () async {
    final asked = await finished((await jobs.add('app', 'frage'))!);
    expect((asked.state, asked.branch), (JobState.done, null));
    expect(await git(['branch', '--format=%(refname:short)']), 'main');
    expect(Directory('${dir.path}/jobs/app-${asked.id}').existsSync(), false);

    final open = await finished((await jobs.add('app', 'offen'))!);
    expect(open.branch, isNotNull);
    expect(
      File('${dir.path}/jobs/app-${open.id}/offen.txt').existsSync(),
      isTrue,
    );
  });

  test('nacheinander, anhalten, Fehler', () async {
    final long = (await jobs.add('app', 'warte'))!;
    final waiting = (await jobs.add('app', 'zwei'))!;
    final broken = (await jobs.add('app', 'kaputt'))!;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect((long.state, waiting.state), (JobState.running, JobState.queued));
    await jobs.stop(waiting);
    await jobs.stop(long);
    await finished(broken);
    expect(
      [long.state, waiting.state, broken.state],
      [JobState.stopped, JobState.stopped, JobState.failed],
    );
  });

  test('zu lang: abgebrochen', () async {
    jobs = await open(timeout: const Duration(milliseconds: 300));
    final job = await finished((await jobs.add('app', 'warte'))!);
    expect(job.state, JobState.failed);
    expect(job.result, contains('abgebrochen'));
  });

  test('nach einem Neustart läuft nichts von selbst weiter', () async {
    final job = (await jobs.add('app', 'warte'))!;
    final restarted = await open();
    expect(restarted.find(job.id)!.state, JobState.failed);
    await jobs.stop(job);
    await finished(job);
  });

  test('fester Befehl läuft im Projekt selbst, ohne Claude', () async {
    final job = await finished((await jobs.addCommand('Scrape'))!);
    expect((job.state, job.result), (JobState.done, 'Gesamt: 5 neu'));
    expect(File('${repo.path}/daten.txt').readAsStringSync(), 'treffer\n');
    expect(await git(['branch', '--format=%(refname:short)']), 'main');

    final broken = await finished((await jobs.addCommand('Kaputt'))!);
    expect((broken.state, broken.result), (JobState.failed, 'Grund'));
    for (final name in ['rm -rf', 'Fremd', '']) {
      expect(await jobs.addCommand(name), isNull);
    }
  });

  test('fester Befehl: nur einmal zugleich, anhalten trifft alles', () async {
    final job = (await jobs.addCommand('Lang'))!;
    expect((await jobs.addCommand('Lang'))!.id, job.id);
    final child = File('${repo.path}/kind.txt');
    while (!child.existsSync() || child.readAsStringSync().trim().isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    await jobs.stop(job);
    await finished(job);
    expect(job.state, JobState.stopped);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final pid = child.readAsStringSync().trim();
    expect((await Process.run('kill', ['-0', pid])).exitCode, isNot(0));
  });

  test('fester Befehl wartet nicht auf Reste im Hintergrund', () async {
    final watch = Stopwatch()..start();
    final job = await finished((await jobs.addCommand('Hintergrund'))!);
    expect(job.result, 'Gesamt: da');
    expect(watch.elapsed, lessThan(const Duration(seconds: 4)));
  });

  test('Liste der Befehle lesen', () {
    final file = File('${dir.path}/commands.json');
    expect(loadCommands(file), isEmpty);
    final example = loadCommands(File('commands.example.json')).single;
    expect(example.run, ['npm', 'run', 'scrape']);
    expect(
      example.summary('\x1B[1mGesamt: 2 neu\x1B[0m\nTabelle\nMails: 1 ok'),
      'Gesamt: 2 neu\nMails: 1 ok',
    );
    expect(example.summary('1\n2\n3\n4\n5\n\n6'), '2\n3\n4\n5\n6');
    for (final broken in [
      '[{"name": "x"}]',
      '{}',
      '[{"name": "x", "project": "p", "run": []}]',
      '[{"name": "x", "project": "p", "run": ["a"], "say": "("}]',
    ]) {
      file.writeAsStringSync(broken);
      expect(() => loadCommands(file), throwsFormatException);
    }
  });

  test('über HTTP', () async {
    final server = await VoiceServer(
      token: 't',
      stt: testStt,
      tts: testTts,
      jobs: jobs,
    ).start(0);
    final client = HttpClient();
    addTearDown(() => server.close(force: true));
    addTearDown(() => client.close(force: true));
    Future<(int, Map<String, Object?>)> send(
      String method,
      String path, [
      Object? body,
    ]) async {
      final request = await client.open(method, '127.0.0.1', server.port, path);
      request.headers.set('authorization', 'Bearer t');
      if (body != null) request.add(utf8.encode(jsonEncode(body)));
      final response = await request.close();
      final text = await utf8.decoder.bind(response).join();
      return (response.statusCode, jsonDecode(text) as Map<String, Object?>);
    }

    expect((await send('GET', '/projects')).$2, {
      'projects': ['app'],
    });
    final (status, job) = await send('POST', '/jobs', {
      'project': 'app',
      'text': 'hallo',
    });
    expect(status, 200);
    await finished(jobs.find(job['id']! as String)!);
    expect((await send('GET', '/jobs/${job['id']}')).$2['state'], 'done');
    expect((await send('GET', '/jobs')).$2['jobs'], hasLength(1));
    expect((await send('POST', '/jobs/${job['id']}/stop')).$1, 200);
    expect((await send('GET', '/commands')).$2['commands'], hasLength(5));
    final (_, command) = await send('POST', '/commands', {'text': 'Scrape'});
    expect(command['command'], 'Scrape');
    await finished(jobs.find(command['id']! as String)!);
    expect((await send('POST', '/commands', {'text': 'x'})).$1, 404);
    expect((await send('GET', '/jobs/x')).$1, 404);
    expect((await send('POST', '/jobs', {'text': 'x'})).$1, 400);
    expect(
      (await send('POST', '/jobs', {'project': 'x', 'text': 'x'})).$1,
      404,
    );
  });
}
