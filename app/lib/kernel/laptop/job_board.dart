import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../voice/voice.dart';
import 'job.dart';

/// Anfrage an den Laptop. Wirft [VoiceException].
typedef LaptopSend = Future<Map<String, Object?>> Function(
  String method,
  String path, [
  Map<String, Object?>? body,
]);

/// Die Aufträge am Laptop. Fragt nach, solange einer vom Handy läuft, und
/// meldet ihn, wenn er fertig ist.
class JobBoard extends ChangeNotifier {
  JobBoard({required this._send, required this._onFinished});

  static const _key = 'claude.open';
  static const _interval = Duration(seconds: 15);

  final LaptopSend _send;
  final Future<void> Function(Job job) _onFinished;

  /// Vom Handy gestartet und noch nicht als fertig gemeldet.
  final _open = <String>{};
  Timer? _timer;
  bool _refreshing = false;

  /// Neueste zuerst.
  List<Job> get jobs => _jobs;
  List<Job> _jobs = const [];

  /// Warum die Liste nicht aktuell ist.
  String? get error => _error;
  String? _error;

  /// Auch was fertig wurde, während die App zu war, wird noch gemeldet.
  Future<void> load() async {
    final saved = await HomeWidget.getWidgetData<String>(_key) ?? '';
    _open.addAll(saved.split(',').where((id) => id.isNotEmpty));
    if (_open.isNotEmpty) await refresh();
  }

  Future<List<String>> projects() async =>
      ((await _send('GET', 'projects'))['projects']! as List).cast();

  /// Feste Befehle, wie sie der Laptop beschreibt.
  Future<List<Object?>> commands() async =>
      (await _send('GET', 'commands'))['commands']! as List;

  Future<void> start(String project, String text) async =>
      _started(await _send('POST', 'jobs', {'project': project, 'text': text}));

  Future<void> startCommand(String name) async =>
      _started(await _send('POST', 'commands', {'text': name}));

  Future<void> _started(Map<String, Object?> json) async {
    final job = Job.fromJson(json);
    // Ein Befehl, der schon läuft, kommt als derselbe Auftrag zurück.
    _jobs = [job, ..._jobs.where((other) => other.id != job.id)];
    _open.add(job.id);
    notifyListeners();
    _schedule();
    await _save();
  }

  Future<void> stop(Job job) async {
    await _send('POST', 'jobs/${job.id}/stop');
    // Wer selbst anhält, braucht keine Meldung.
    _open.remove(job.id);
    await _save();
    await refresh();
  }

  /// Wirft nicht: Der Grund steht in [error].
  Future<void> refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final rows = (await _send('GET', 'jobs'))['jobs']! as List;
      _jobs = [
        for (final row in rows) Job.fromJson(row as Map<String, Object?>),
      ];
      _error = null;
      await _report();
    } on VoiceException catch (e) {
      _error = e.message;
    } finally {
      _refreshing = false;
      _schedule();
      notifyListeners();
    }
  }

  Future<void> _report() async {
    final running = {
      for (final job in _jobs)
        if (job.state.isOpen) job.id,
    };
    final finished = _open.difference(running);
    if (finished.isEmpty) return;
    _open.removeAll(finished);
    await _save();
    for (final job in _jobs) {
      if (finished.contains(job.id)) await _onFinished(job);
    }
  }

  void _schedule() {
    _timer?.cancel();
    _timer = _open.isEmpty ? null : Timer(_interval, refresh);
  }

  Future<void> _save() => HomeWidget.saveWidgetData(_key, _open.join(','));

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
