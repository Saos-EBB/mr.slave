import 'package:material_ui/material_ui.dart';

import '../../kernel/laptop/job.dart';
import '../../kernel/laptop/job_board.dart';
import '../../kernel/ui/theme.dart';
import '../../kernel/ui/widgets.dart';
import '../../kernel/voice/voice.dart';
import 'new_job_page.dart';

Color _color(JobState state) => switch (state) {
  JobState.running => AppColors.accent,
  JobState.done => AppColors.done,
  JobState.failed => AppColors.error,
  JobState.queued || JobState.stopped => AppColors.textSoft,
};

/// Alle Aufträge, neueste zuerst.
class JobsTab extends StatefulWidget {
  const JobsTab({required this.board, super.key});

  final JobBoard board;

  @override
  State<JobsTab> createState() => _JobsTabState();
}

class _JobsTabState extends State<JobsTab> {
  @override
  void initState() {
    super.initState();
    widget.board.refresh();
  }

  void _push(Widget page) =>
      Navigator.push<Object?>(context, MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.board,
    builder: (context, _) {
      final (:jobs, :error) = (
        jobs: widget.board.jobs,
        error: widget.board.error,
      );
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          OutlinedButton(
            onPressed: () => _push(NewJobPage(board: widget.board)),
            child: const Text('Neuer Auftrag'),
          ),
          const SizedBox(height: 16),
          if (error != null)
            Text(error, style: const TextStyle(color: AppColors.error))
          else if (jobs.isEmpty)
            const Text(
              'Noch kein Auftrag. Sag zum Beispiel: "Claude, schau in '
              'saosgone, was offen ist."',
              style: TextStyle(color: AppColors.textSoft),
            ),
          for (final job in jobs)
            InkWell(
              onTap: () => _push(_JobPage(board: widget.board, id: job.id)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    _heading(job),
                    Text(
                      job.text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

Widget _heading(Job job) => Wrap(
  spacing: 12,
  children: [
    Text(job.project, style: const TextStyle(color: AppColors.textSoft)),
    Text(job.state.label, style: TextStyle(color: _color(job.state))),
  ],
);

class _JobPage extends StatefulWidget {
  const _JobPage({required this.board, required this.id});

  final JobBoard board;
  final String id;

  @override
  State<_JobPage> createState() => _JobPageState();
}

class _JobPageState extends State<_JobPage> {
  String? _error;

  Future<void> _stop(Job job) async {
    if (!await confirm(
      context,
      question: 'Auftrag anhalten?',
      action: 'Anhalten',
    )) {
      return;
    }
    try {
      await widget.board.stop(job);
    } on VoiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Auftrag')),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: widget.board,
        builder: (context, _) {
          final job = widget.board.jobs
              .where((job) => job.id == widget.id)
              .firstOrNull;
          if (job == null) return const SizedBox();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _heading(job),
              const SizedBox(height: 16),
              SelectableText(job.text),
              if (job.result.isNotEmpty) ...[
                const Divider(height: 32),
                SelectableText(job.result),
              ],
              if (job.branch case final branch?) ...[
                const SizedBox(height: 16),
                SelectableText(
                  'Zweig: $branch',
                  style: const TextStyle(color: AppColors.textSoft),
                ),
              ],
              if (_error case final error?) ...[
                const SizedBox(height: 16),
                Text(error, style: const TextStyle(color: AppColors.error)),
              ],
              if (job.state.isOpen) ...[
                const SizedBox(height: 24),
                OutlinedButton(
                  onPressed: () => _stop(job),
                  child: const Text('Anhalten'),
                ),
              ],
            ],
          );
        },
      ),
    ),
  );
}
