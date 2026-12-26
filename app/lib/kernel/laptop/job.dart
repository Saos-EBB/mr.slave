enum JobState {
  queued('wartet'),
  running('läuft'),
  done('fertig'),
  failed('nicht geklappt'),
  stopped('angehalten');

  const JobState(this.label);
  final String label;

  bool get isOpen => this == queued || this == running;
}

/// Ein Auftrag an Claude Code oder ein fester Befehl, wie ihn der Laptop
/// meldet.
class Job {
  const Job({
    required this.id,
    required this.project,
    required this.text,
    required this.state,
    this.result = '',
    this.branch,
    this.command,
  });

  Job.fromJson(Map<String, Object?> json)
    : id = json['id']! as String,
      project = json['project']! as String,
      text = json['text']! as String,
      state = JobState.values.byName(json['state']! as String),
      result = json['result']! as String,
      branch = json['branch'] as String?,
      command = json['command'] as String?;

  final String id;
  final String project;
  final String text;
  final JobState state;
  final String result;

  /// Zweig mit den Änderungen, `null` ohne Änderungen.
  final String? branch;

  /// Name des festen Befehls, `null` bei Claude.
  final String? command;
}
