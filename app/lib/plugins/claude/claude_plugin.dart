import 'package:flutter/widgets.dart';

import '../../kernel/laptop/job_board.dart';
import '../../kernel/plugin/plugin.dart';
import '../../kernel/voice/synonyms.dart';
import 'jobs_tab.dart';
import 'new_job_page.dart';

/// Aufträge an Claude Code am Laptop. Nichts läuft ohne "Starten" am Handy.
class ClaudePlugin extends MiniclawPlugin {
  ClaudePlugin(this.board);

  final JobBoard board;

  @override
  String get id => 'claude';

  @override
  String get name => 'Claude';

  @override
  Widget buildTab(PluginContext context) => JobsTab(board: board);

  /// Whisper kennt den Namen nicht. "Cloud" zählt nur, wo Claude angesprochen
  /// ist, "Cloud-Backup prüfen" bleibt.
  @override
  String hear(String heard) => heard
      .replaceAllMapped(
        RegExp(
          r'(?<![\wäöüß])(?:klaude?|laude|clau?de?|klod)(?![\wäöüß])',
          caseSensitive: false,
        ),
        (_) => 'Claude',
      )
      .replaceFirstMapped(
        RegExp(
          r'^((?:(?:sagt?|fragt?|lass|auftrag(?: an| für)?|aufgabe(?: an| für)?) '
          r')cloud|cloud(?=,| (?:im?|soll|kann|mach|schau)\b))',
          caseSensitive: false,
        ),
        (m) =>
            m[1]!.replaceFirst(RegExp('cloud', caseSensitive: false), 'Claude'),
      )
      // "Auftrag für Claude. Schau ..." ist ein Satz.
      .replaceFirstMapped(
        RegExp(r'^((?:\S+ ){0,2}Claude)\. '),
        (m) => '${m[1]}, ',
      );

  @override
  List<SpokenAction> get spokenActions => const [
    SpokenAction(
      id: 'claude.job',
      label: 'Auftrag an Claude',
      command: 'claude …',
      evenWithTime: true,
      takesRest: true,
      synonyms: [
        'auftrag an claude …',
        'auftrag für claude …',
        'aufgabe an claude …',
        'aufgabe für claude …',
        'neuer auftrag …',
        'auftrag …',
        'sag claude …',
        'frag claude …',
        'lass claude …',
      ],
    ),
    SpokenAction(
      id: 'claude.status',
      label: 'Stand der Aufträge',
      command: 'zeig die aufträge',
      synonyms: [
        'aufträge',
        'zeig mir die aufträge',
        'was macht claude',
        'was macht der auftrag',
        'wie läuft der auftrag',
        'wie weit ist claude',
        'wie weit ist der auftrag',
        'ist claude fertig',
        'ist der auftrag fertig',
      ],
    ),
  ];

  @override
  List<VoicePattern> get voicePatterns => [
    VoicePattern(
      RegExp(r'^claude[,:]? (.+)$', caseSensitive: false),
      (m, _) async => VoiceReply(
        'Auftrag prüfen und starten',
        page: NewJobPage(
          board: board,
          text: m[1]![0].toUpperCase() + m[1]!.substring(1),
        ),
      ),
    ),
    VoicePattern(
      RegExp(r'^zeig die aufträge$', caseSensitive: false),
      (_, _) async => VoiceReply(await _status()),
    ),
  ];

  @override
  Future<List<ReportPart>> report(PluginContext context) async {
    await board.refresh();
    final lines = [
      for (final job in board.jobs.take(5))
        if (job.state.isOpen)
          '${job.project} ${job.state.label}'
        else if (job.branch != null)
          '${job.project} ${job.state.label}, Änderungen auf ${job.branch}',
    ];
    return [
      if (lines.isNotEmpty)
        (title: 'Aufträge an Claude', lines: lines, details: null),
    ];
  }

  Future<String> _status() async {
    await board.refresh();
    if (board.error case final error?) return error;
    final open = board.jobs.where((job) => job.state.isOpen);
    if (open.isNotEmpty) {
      return [for (final job in open) '${job.project} ${job.state.label}']
          .join(', ');
    }
    final last = board.jobs.firstOrNull;
    return last == null
        ? 'Noch kein Auftrag'
        : '${last.project} ${last.state.label}: ${last.result}';
  }
}
