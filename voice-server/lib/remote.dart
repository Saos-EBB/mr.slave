import 'dart:async';

/// Wie weit ein Befehl vom Desktop am Handy ist.
enum RemoteStatus {
  /// Liegt noch hier.
  queued,

  /// Das Handy hat ihn.
  taken,

  /// Das Handy wartet, etwa aufs Entsperren. Abbrechen geht noch.
  waiting,

  /// Ab hier lässt er sich nicht mehr aufhalten.
  sending,
  done,
  failed,
  cancelled;

  bool get isFinal => index >= done.index;
}

class RemoteCommand {
  RemoteCommand({
    required this.id,
    required this.op,
    required this.args,
    required this.expires,
  });

  final String id;
  final String op;
  final Object? args;

  /// Danach holt ihn das Handy nicht mehr ab. `null`: Er bleibt liegen.
  final DateTime? expires;
  RemoteStatus status = RemoteStatus.queued;
  Object? result;
  String? error;
  DateTime? finished;

  Map<String, Object?> toJson() => {
    'status': status.name,
    'result': result,
    'error': error,
  };
}

/// Briefkasten zwischen Desktop und Handy. Befehle gehen zum Handy, dessen
/// Stand geht zum Desktop. Alles liegt nur im Speicher: Nach einem Neustart
/// schicken beide Seiten von selbst nach, was fehlt.
class Remote {
  Remote({this.wait = const Duration(seconds: 25)});

  /// So lange bleibt eine Anfrage offen, wenn es nichts Neues gibt.
  final Duration wait;

  static const _keep = Duration(minutes: 10);
  static const _unreachable = 'Das Handy ist nicht erreichbar';

  final _commands = <String, RemoteCommand>{};
  Object? _state;

  /// Beginnt nach jedem Neustart höher als davor.
  int _revision = DateTime.now().millisecondsSinceEpoch;
  DateTime? _seen;
  var _changed = Completer<void>();

  bool get isOnline =>
      _seen != null &&
      DateTime.now().difference(_seen!) < wait + const Duration(seconds: 10);

  /// Dieselbe [id] zählt nur einmal.
  RemoteCommand send(String id, String op, Object? args, Duration? ttl) {
    _cleanUp();
    final command = _commands.putIfAbsent(
      id,
      () => RemoteCommand(
        id: id,
        op: op,
        args: args,
        expires: ttl == null ? null : DateTime.now().add(ttl),
      ),
    );
    _notify();
    return command;
  }

  /// Antwortet, sobald der Stand ein anderer als [known] ist.
  Future<RemoteCommand?> result(String id, String? known) async {
    await _until(() {
      final command = _commands[id];
      return command == null || command.status.name != known;
    });
    return _commands[id];
  }

  /// Wirkt nur, solange nichts unterwegs ist.
  RemoteCommand? cancel(String id) {
    final command = _commands[id];
    if (command != null && command.status.index < RemoteStatus.sending.index) {
      _finish(command, RemoteStatus.cancelled);
    }
    return command;
  }

  /// Der nächste Befehl fürs Handy. [active] hat es schon.
  Future<RemoteCommand?> next(Set<String> active) async {
    _seen = DateTime.now();
    for (final command in _commands.values) {
      if (command.status.isFinal ||
          command.status == RemoteStatus.queued ||
          active.contains(command.id)) {
        continue;
      }
      // Unterwegs verloren oder die App am Handy ist neu gestartet.
      if (command.status == RemoteStatus.sending) {
        _finish(
          command,
          RemoteStatus.failed,
          error: 'Nicht sicher, ob es geklappt hat. Bitte am Handy nachsehen',
        );
      } else if (command.expires == null ||
          command.status == RemoteStatus.taken) {
        // Läuft gleich ab, wenn seine Zeit um ist. Was das Handy schon einmal
        // bekommen hat, führt es nicht nochmal aus.
        command.status = RemoteStatus.queued;
      } else {
        _finish(
          command,
          RemoteStatus.failed,
          error: 'Das Handy hat neu gestartet, nichts passiert',
        );
      }
    }
    _notify();
    RemoteCommand? found() => _commands.values
        .where((c) => c.status == RemoteStatus.queued)
        .firstOrNull;
    await _until(() => found() != null);
    _seen = DateTime.now();
    return found()?..status = RemoteStatus.taken;
  }

  /// `false`, wenn der Befehl inzwischen abgebrochen ist.
  bool update(String id, RemoteStatus status, {Object? result, String? error}) {
    _seen = DateTime.now();
    final command = _commands[id];
    if (command == null || command.status.isFinal) return false;
    if (status.isFinal) {
      _finish(command, status, result: result, error: error);
    } else {
      command.status = status;
      _notify();
    }
    return true;
  }

  bool get hasState => _state != null;

  void push(Object state) {
    _seen = DateTime.now();
    _state = state;
    _revision++;
    _notify();
  }

  /// Der Stand vom Handy, sobald er neuer als [known] ist, sonst ohne "state".
  Future<Map<String, Object?>> pull(int? known) async {
    final wasOnline = isOnline;
    await _until(
      () =>
          (_state != null && _revision != known) ||
          (known != null && isOnline != wasOnline),
    );
    final isNew = _state != null && _revision != known;
    return {
      'online': isOnline,
      if (isNew) 'revision': _revision,
      if (isNew) 'state': _state,
    };
  }

  void _finish(
    RemoteCommand command,
    RemoteStatus status, {
    Object? result,
    String? error,
  }) {
    command
      ..status = status
      ..result = result
      ..error = error
      ..finished = DateTime.now();
    _notify();
  }

  void _expire() {
    final now = DateTime.now();
    for (final command in _commands.values) {
      if (command.status == RemoteStatus.queued &&
          (command.expires?.isBefore(now) ?? false)) {
        _finish(command, RemoteStatus.failed, error: _unreachable);
      }
    }
  }

  void _cleanUp() {
    final old = DateTime.now().subtract(_keep);
    _commands.removeWhere((_, c) => c.finished?.isBefore(old) ?? false);
  }

  void _notify() {
    final changed = _changed;
    _changed = Completer();
    changed.complete();
  }

  Future<void> _until(bool Function() ready) async {
    final end = DateTime.now().add(wait);
    while (true) {
      _expire();
      final left = end.difference(DateTime.now());
      if (ready() || left <= Duration.zero) return;
      // Jede Sekunde nachsehen, ob etwas abgelaufen ist.
      const tick = Duration(seconds: 1);
      await _changed.future.timeout(
        left < tick ? left : tick,
        onTimeout: () {},
      );
    }
  }
}
