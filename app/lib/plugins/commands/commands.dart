import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../../kernel/laptop/job_board.dart';
import '../../kernel/voice/voice.dart';

/// Ein fester Befehl. Was läuft, steht am Laptop, das Handy schickt nur den
/// Namen.
class LaptopCommand {
  LaptopCommand.fromJson(Map<String, Object?> json)
    : name = json['name']! as String,
      project = json['project']! as String,
      run = json['run']! as String,
      spoken = RegExp(
        '^(?:claude[,:]? )?'
        '(?:${RegExp.escape(json['name']! as String)}'
        '${json['say'] == null ? '' : '|${json['say']}'})\$',
        caseSensitive: false,
      );

  final String name;
  final String project;

  /// Nur zum Anzeigen.
  final String run;

  /// Passt auf den ganzen gesprochenen Satz.
  final RegExp spoken;
}

/// Die festen Befehle vom Laptop. Der letzte Stand bleibt am Handy, damit die
/// Sprache sie gleich nach dem Öffnen kennt.
class LaptopCommands extends ChangeNotifier {
  LaptopCommands._(this._board);

  static const _key = 'commands';

  static Future<LaptopCommands> load(JobBoard board) async {
    final commands = LaptopCommands._(board);
    final saved = await HomeWidget.getWidgetData<String>(_key);
    if (saved != null) commands._read(jsonDecode(saved) as List);
    return commands;
  }

  final JobBoard _board;

  List<LaptopCommand> get all => _all;
  List<LaptopCommand> _all = const [];

  /// Warum die Liste nicht aktuell ist.
  String? get error => _error;
  String? _error;

  /// Wirft nicht: Der Grund steht in [error].
  Future<void> refresh() async {
    try {
      final rows = await _board.commands();
      _read(rows);
      _error = null;
      await HomeWidget.saveWidgetData(_key, jsonEncode(rows));
    } on VoiceException catch (e) {
      _error = e.message;
    }
    notifyListeners();
  }

  void _read(List<Object?> rows) => _all = [
    for (final row in rows)
      LaptopCommand.fromJson(row! as Map<String, Object?>),
  ];
}
