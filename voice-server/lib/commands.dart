import 'dart:convert';
import 'dart:io';

/// Ein fester Befehl. Das Handy kennt nur den Namen, was läuft, steht am Laptop.
class LaptopCommand {
  LaptopCommand({
    required this.name,
    required this.project,
    required this.run,
    this.say,
    this.show,
  }) {
    if (name.isEmpty || run.isEmpty) {
      throw const FormatException('name und run dürfen nicht leer sein');
    }
  }

  factory LaptopCommand.fromJson(Map<String, Object?> json) => LaptopCommand(
    name: json['name']! as String,
    project: json['project']! as String,
    run: (json['run']! as List).cast<String>().toList(),
    say: _pattern(json['say'])?.pattern,
    show: _pattern(json['show']),
  );

  final String name;

  /// Projektordner, in dem der Befehl läuft.
  final String project;

  /// Programm und Argumente, ohne Shell.
  final List<String> run;

  /// So klingt er gesprochen, als regulärer Ausdruck. Der Name gilt immer.
  final String? say;

  /// Diese Zeilen der Ausgabe kommen aufs Handy, sonst die letzten fünf.
  final RegExp? show;

  Map<String, Object?> toJson() => {
    'name': name,
    'project': project,
    'run': run.join(' '),
    'say': say,
  };

  /// Kurzfassung der Ausgabe.
  String summary(String output) {
    final lines = [
      for (final line in output.replaceAll(_ansi, '').split('\n'))
        // Fortschritt überschreibt sich selbst, es zählt der letzte Stand.
        if (line.trimRight().split('\r').last.trim() case final text
            when text.isNotEmpty)
          text,
    ];
    final shown = [
      for (final line in lines)
        if (show?.hasMatch(line) ?? false) line,
    ];
    if (shown.isNotEmpty) return shown.join('\n');
    return lines.skip(lines.length > 5 ? lines.length - 5 : 0).join('\n');
  }

  static final _ansi = RegExp(r'\x1B\[[0-?]*[ -/]*[@-~]');

  static RegExp? _pattern(Object? value) =>
      value == null ? null : RegExp(value as String, caseSensitive: false);
}

/// Liest die Liste. Fehlt die Datei, gibt es keine festen Befehle. Wirft
/// [FormatException], wenn etwas darin nicht stimmt.
List<LaptopCommand> loadCommands(File file) {
  if (!file.existsSync()) return const [];
  try {
    final commands = [
      for (final row in jsonDecode(file.readAsStringSync()) as List)
        LaptopCommand.fromJson(row as Map<String, Object?>),
    ];
    if ({for (final c in commands) c.name}.length != commands.length) {
      throw const FormatException('Name doppelt');
    }
    return commands;
  } on TypeError {
    throw const FormatException(
      'name, project und run gehören in jeden Befehl',
    );
  }
}
