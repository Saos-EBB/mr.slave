import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'commands.dart';

enum JobState { queued, running, done, failed, stopped }

/// Ein Auftrag an Claude Code oder ein fester Befehl.
class Job {
  Job({
    required this.id,
    required this.project,
    required this.text,
    this.state = JobState.queued,
    this.result = '',
    this.branch,
    this.command,
  });

  factory Job.fromJson(Map<String, Object?> json) => Job(
    id: json['id']! as String,
    project: json['project']! as String,
    text: json['text']! as String,
    state: JobState.values.byName(json['state']! as String),
    result: json['result']! as String,
    branch: json['branch'] as String?,
    command: json['command'] as String?,
  );

  final String id;
  final String project;
  final String text;
  JobState state;

  /// Was Claude zum Schluss sagt, oder warum es nicht ging.
  String result;

  /// Zweig mit den Änderungen, `null` ohne Änderungen.
  String? branch;

  /// Name des festen Befehls, `null` bei Claude.
  final String? command;

  Map<String, Object?> toJson() => {
    'id': id,
    'project': project,
    'text': text,
    'state': state.name,
    'result': result,
    'branch': branch,
    'command': command,
  };
}

/// Führt Aufträge nacheinander mit Claude Code aus. Jeder bekommt eine eigene
/// Arbeitskopie (git worktree) und einen eigenen Zweig, damit nichts anfasst,
/// woran gerade jemand arbeitet. Feste Befehle laufen dagegen ohne Claude
/// direkt im Projekt, weil sie dessen Daten brauchen.
class Jobs {
  Jobs._(this._claude, this._root, this._store, this._timeout, this.commands);

  /// [root]: Ordner mit den Projekten. [store]: Aufträge und Arbeitskopien.
  static Future<Jobs> open({
    required String claude,
    required Directory root,
    required Directory store,
    Duration timeout = const Duration(hours: 1),
    List<LaptopCommand> commands = const [],
  }) async {
    final jobs = Jobs._(claude, root, store, timeout, commands);
    await store.create(recursive: true);
    if (await jobs._file.exists()) {
      final rows = jsonDecode(await jobs._file.readAsString()) as List;
      jobs._jobs.addAll(rows.cast<Map<String, Object?>>().map(Job.fromJson));
    }
    // Ohne neues OK läuft nach einem Neustart nichts von selbst weiter.
    for (final job in jobs._jobs) {
      if (_isOpen(job)) {
        job
          ..state = JobState.failed
          ..result = 'Der Laptop-Dienst wurde neu gestartet.';
      }
    }
    return jobs;
  }

  static const _maxJobs = 50;

  static const _instructions =
      'Der Auftrag kommt gesprochen vom Handy, einzelne Wörter können falsch '
      'erkannt sein. Niemand kann Rückfragen beantworten: Ist etwas '
      'Wesentliches unklar, ändere nichts und sag, was du wissen musst. Du '
      'arbeitest in einer eigenen Arbeitskopie auf einem eigenen Zweig. '
      'Ändere nur Dateien darin, committe deine Änderungen dort, pushe und '
      'merge nichts. Ist kein Git-Autor eingerichtet, nimm den vom letzten '
      'Commit und nie eine andere E-Mail-Adresse. Zum Schluss antwortest du auf Deutsch in höchstens vier '
      'kurzen Sätzen ohne Markdown: was du gemacht hast und was offen ist.';

  final String _claude;
  final Directory _root;
  final Directory _store;
  final Duration _timeout;

  /// Was das Handy ohne Claude starten darf.
  final List<LaptopCommand> commands;
  final _jobs = <Job>[];
  void Function()? _kill;
  Job? _running;

  File get _file => File('${_store.path}/jobs.json');

  bool get isBusy => _running != null;

  /// Neueste zuerst.
  List<Job> get all => _jobs.reversed.toList();

  Job? find(String id) => _jobs.where((job) => job.id == id).firstOrNull;

  /// Git-Projekte, zuletzt benutzte zuerst.
  Future<List<String>> projects() async {
    final found = <(String, DateTime)>[];
    await for (final dir in _root.list(followLinks: false)) {
      final name = dir.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
      final log = File('${dir.path}/.git/logs/HEAD');
      if (dir is! Directory || !log.existsSync()) continue;
      found.add((name, log.lastModifiedSync()));
    }
    found.sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final (name, _) in found) name];
  }

  /// `null`, wenn es das Projekt nicht gibt.
  Future<Job?> add(String project, String text) async {
    if (!(await projects()).contains(project)) return null;
    return _enqueue(project, text);
  }

  /// `null`, wenn es den Befehl oder sein Projekt nicht gibt. Läuft er schon,
  /// startet er kein zweites Mal.
  Future<Job?> addCommand(String name) async {
    final command = _command(name);
    if (command == null) return null;
    if (!(await projects()).contains(command.project)) return null;
    final open = _jobs.where((job) => job.command == name && _isOpen(job));
    return open.firstOrNull ??
        await _enqueue(command.project, name, command: name);
  }

  LaptopCommand? _command(String? name) =>
      commands.where((c) => c.name == name).firstOrNull;

  static bool _isOpen(Job job) =>
      job.state == JobState.queued || job.state == JobState.running;

  Future<Job> _enqueue(String project, String text, {String? command}) async {
    final now = DateTime.now();
    String two(int n) => '$n'.padLeft(2, '0');
    final day = '${two(now.month)}${two(now.day)}';
    final time = '${two(now.hour)}${two(now.minute)}${two(now.second)}';
    var id = '$day-$time';
    for (var i = 2; find(id) != null; i++) {
      id = '$day-$time-$i';
    }
    final job = Job(id: id, project: project, text: text, command: command);
    _jobs.add(job);
    await _save();
    unawaited(_next());
    return job;
  }

  Future<void> stop(Job job) async {
    if (!_isOpen(job)) return;
    job
      ..state = JobState.stopped
      ..result = 'Angehalten.';
    if (job == _running) _kill?.call();
    await _save();
  }

  Future<void> _save() async {
    if (_jobs.length > _maxJobs) _jobs.removeRange(0, _jobs.length - _maxJobs);
    final temp = File('${_file.path}.tmp');
    temp.writeAsStringSync(jsonEncode(_jobs), flush: true);
    temp.renameSync(_file.path);
  }

  Future<void> _next() async {
    if (_running != null) return;
    final job = _jobs.where((j) => j.state == JobState.queued).firstOrNull;
    if (job == null) return;
    _running = job;
    job.state = JobState.running;
    await _save();
    try {
      if (job.command == null) {
        await _run(job);
      } else {
        await _runCommand(job);
      }
    } catch (e, stack) {
      stderr.writeln('Auftrag ${job.id}: $e\n$stack');
      if (job.state == JobState.running) {
        job
          ..state = JobState.failed
          ..result = 'Das hat nicht geklappt, siehe Server-Log.';
      }
    }
    _running = null;
    await _save();
    unawaited(_next());
  }

  Future<void> _run(Job job) async {
    final repo = '${_root.path}/${job.project}';
    final copy = '${_store.path}/${job.project}-${job.id}';
    final branch = 'miniclaw/${job.id}';
    final start = await _git(repo, ['rev-parse', 'HEAD']);
    await _git(repo, ['worktree', 'add', '-b', branch, copy, start]);
    try {
      if (job.state == JobState.running) await _runClaude(job, copy);
    } finally {
      await _keepOrRemove(job, repo, copy, branch, start);
    }
  }

  Future<void> _runClaude(Job job, String copy) async {
    final process = await Process.start(_claude, [
      '--print',
      ...['--output-format', 'json'],
      ...['--permission-mode', 'auto'],
      // Was nachfragen würde, ist verboten: Es sitzt niemand davor.
      ...['--permission-prompts', 'none'],
      ...['--disallowed-tools', 'Bash(git push *)', 'Bash(git push)'],
      ...['--append-system-prompt', _instructions],
      ...['--name', 'Handy: ${job.project}'],
    ], workingDirectory: copy);
    _kill = process.kill;
    // Der Auftrag geht über stdin, sonst könnte er wie eine Option aussehen.
    process.stdin.write(job.text);
    process.stdin.close().ignore();
    final out = process.stdout.transform(utf8.decoder).join();
    final err = process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .join();
    if (!await _finished(job, process)) return;
    final Map<String, Object?> json;
    try {
      json = jsonDecode(await out) as Map<String, Object?>;
    } on FormatException {
      stderr.writeln('Auftrag ${job.id}: ${await err}');
      job
        ..state = JobState.failed
        ..result = 'Claude Code hat nicht geantwortet, siehe Server-Log.';
      return;
    }
    final text = json['result'];
    job
      ..state = json['is_error'] == true ? JobState.failed : JobState.done
      ..result = text is String && text.isNotEmpty ? text : 'Fertig.';
  }

  Future<void> _runCommand(Job job) async {
    final command = _command(job.command)!;
    // Eigene Prozessgruppe: npm startet weitere Programme, anhalten muss alle
    // treffen.
    final process = await Process.start('setsid', [
      ...command.run,
    ], workingDirectory: '${_root.path}/${command.project}');
    _kill = () => Process.runSync('kill', ['-TERM', '--', '-${process.pid}']);
    process.stdin.close().ignore();
    final output = StringBuffer();
    Future<void> collect(Stream<List<int>> stream) => stream
        .transform(const Utf8Decoder(allowMalformed: true))
        .forEach(output.write);
    final read = Future.wait([
      collect(process.stdout),
      collect(process.stderr),
    ]);
    if (!await _finished(job, process)) return;
    // Was der Befehl im Hintergrund weiterlaufen lässt, hält die Ausgabe offen.
    await read.timeout(const Duration(seconds: 2), onTimeout: () => const []);
    final ok = await process.exitCode == 0;
    if (!ok) stderr.writeln('Befehl ${job.id}:\n$output');
    final summary = command.summary('$output');
    job
      ..state = ok ? JobState.done : JobState.failed
      ..result = summary.isEmpty ? (ok ? 'Fertig.' : 'Ohne Meldung.') : summary;
  }

  /// Wartet auf das Ende. `false`, wenn der Auftrag angehalten wurde oder zu
  /// lang gebraucht hat.
  Future<bool> _finished(Job job, Process process) async {
    // Wer beim Starten schon angehalten hat, meint auch diesen Prozess.
    if (job.state != JobState.running) _kill?.call();
    var late = false;
    final timer = Timer(_timeout, () {
      late = true;
      _kill?.call();
    });
    await process.exitCode;
    timer.cancel();
    _kill = null;
    if (job.state != JobState.running) return false;
    if (!late) return true;
    job
      ..state = JobState.failed
      ..result = 'Nach ${_timeout.inMinutes} Minuten abgebrochen.';
    return false;
  }

  /// Eine Arbeitskopie ohne Änderungen kommt weg, sonst bleibt alles liegen.
  Future<void> _keepOrRemove(
    Job job,
    String repo,
    String copy,
    String branch,
    String start,
  ) async {
    final head = await _git(copy, ['rev-parse', 'HEAD']);
    final changes = await _git(copy, ['status', '--porcelain']);
    if (head != start || changes.isNotEmpty) {
      job.branch = branch;
      return;
    }
    await _git(repo, ['worktree', 'remove', copy]);
    await _git(repo, ['branch', '-d', branch]);
  }

  static Future<String> _git(String dir, List<String> args) async {
    final result = await Process.run('git', ['-C', dir, ...args]);
    if (result.exitCode != 0) {
      throw ProcessException('git', args, '${result.stderr}', result.exitCode);
    }
    return (result.stdout as String).trim();
  }
}
