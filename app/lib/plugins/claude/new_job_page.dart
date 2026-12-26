import 'package:material_ui/material_ui.dart';

import '../../kernel/laptop/job_board.dart';
import '../../kernel/ui/theme.dart';
import '../../kernel/ui/widgets.dart';
import '../../kernel/voice/voice.dart';
import 'project.dart';

/// Das OK am Handy: Erst "Starten" schickt den Auftrag los. Gibt beim
/// Schließen die Meldung zurück.
class NewJobPage extends StatefulWidget {
  const NewJobPage({required this.board, this.text = '', super.key});

  final JobBoard board;
  final String text;

  @override
  State<NewJobPage> createState() => _NewJobPageState();
}

class _NewJobPageState extends State<NewJobPage> {
  /// So viele Projekte stehen gleich da, die zuletzt benutzten.
  static const _firstProjects = 6;

  late final _text = TextEditingController(text: widget.text);
  List<String>? _projects;
  String? _project;
  String? _error;
  bool _showAll = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final projects = await widget.board.projects();
      if (!mounted) return;
      setState(() {
        _projects = projects;
        _project ??= projectIn(widget.text, projects);
        _error = null;
      });
    } on VoiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _start() async {
    final text = _text.text.trim();
    final project = _project;
    if (text.isEmpty || project == null) {
      return setState(
        () => _error = text.isEmpty
            ? 'Schreib, was Claude tun soll'
            : 'Wähl ein Projekt',
      );
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.board.start(project, text);
      if (mounted) Navigator.pop(context, 'Auftrag läuft: $project');
    } on VoiceException catch (e) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final projects = _projects;
    final shown = [
      for (final (i, project) in (projects ?? const <String>[]).indexed)
        if (_showAll || i < _firstProjects || project == _project) project,
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Auftrag an Claude')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: _text,
              autofocus: widget.text.isEmpty,
              minLines: 3,
              maxLines: 10,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Auftrag'),
            ),
            const SizedBox(height: 24),
            const Text('Projekt'),
            const SizedBox(height: 8),
            if (projects == null)
              _error == null
                  ? const Text('Moment ...')
                  : OutlinedButton(
                      onPressed: _load,
                      child: const Text('Nochmal versuchen'),
                    )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final project in shown)
                    Choice(
                      label: project,
                      selected: project == _project,
                      onTap: () => setState(() => _project = project),
                    ),
                  if (shown.length < projects.length)
                    TextButton(
                      onPressed: () => setState(() => _showAll = true),
                      child: const Text('Alle zeigen'),
                    ),
                ],
              ),
            const SizedBox(height: 24),
            const Text(
              'Claude arbeitet in einer eigenen Kopie auf einem eigenen Zweig '
              'und pusht nichts.',
              style: TextStyle(color: AppColors.textSoft),
            ),
            const SizedBox(height: 16),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    error,
                    style: const TextStyle(color: AppColors.error),
                  ),
                ),
              ),
            OutlinedButton(
              onPressed: _sending || projects == null ? null : _start,
              child: Text(_sending ? 'Moment ...' : 'Starten'),
            ),
          ],
        ),
      ),
    );
  }
}
