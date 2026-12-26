import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../actions.dart';
import '../day.dart';
import '../entry.dart';
import '../plugin/plugin_host.dart';
import '../todo_inbox.dart';
import '../voice/speech.dart';
import '../voice/voice_commands.dart';
import '../voice/voice_controller.dart';
import 'completion_page.dart';
import 'day_list.dart';
import 'edit_page.dart';
import 'settings_page.dart';
import 'theme.dart';

class MiniclawApp extends StatelessWidget {
  const MiniclawApp({
    required this.actions,
    required this.plugins,
    required this.voice,
    required this.todoInbox,
    required this.onExport,
    required this.onAddWidget,
    required this.onOpenPlan,
    required this.takeTalkKey,
    this.today = Day.today,
    super.key,
  });

  final EntryActions actions;
  final PluginHost plugins;
  final VoiceController voice;
  final TodoInbox todoInbox;
  final Future<bool> Function() onExport;
  final VoidCallback onAddWidget;
  final Future<String?> Function() onOpenPlan;
  final Future<bool> Function() takeTalkKey;
  final Day Function() today;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'miniclaw',
    debugShowCheckedModeBanner: false,
    theme: appTheme,
    themeAnimationDuration: Duration.zero,
    locale: const Locale('de', 'AT'),
    supportedLocales: const [Locale('de', 'AT')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    // Kleinere Systemschrift würde unter 15 rutschen, und Flutters
    // Uhrzeitauswahl stürzt damit ab.
    builder: (context, child) =>
        MediaQuery.withClampedTextScaling(minScaleFactor: 1, child: child!),
    home: ListenableBuilder(
      listenable: Listenable.merge([plugins, voice]),
      builder: (context, _) => _Home(
        actions: actions,
        plugins: plugins,
        voice: voice,
        todoInbox: todoInbox,
        onExport: onExport,
        onAddWidget: onAddWidget,
        onOpenPlan: onOpenPlan,
        takeTalkKey: takeTalkKey,
        today: today,
      ),
    ),
  );
}

class _Home extends StatefulWidget {
  const _Home({
    required this.actions,
    required this.plugins,
    required this.voice,
    required this.todoInbox,
    required this.onExport,
    required this.onAddWidget,
    required this.onOpenPlan,
    required this.takeTalkKey,
    required this.today,
  });

  final EntryActions actions;
  final PluginHost plugins;
  final VoiceController voice;
  final TodoInbox todoInbox;
  final Future<bool> Function() onExport;
  final VoidCallback onAddWidget;
  final Future<String?> Function() onOpenPlan;
  final Future<bool> Function() takeTalkKey;
  final Day Function() today;

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  static const _today = 'Heute';
  static const _week = 'Woche';
  static const _settings = 'Einstellungen';

  // Beim Zurückkommen kann ein neuer Tag sein.
  late final _lifecycle = AppLifecycleListener(
    onResume: () {
      setState(() {});
      widget.actions.reload();
      widget.voice.check();
      _onTalkKey();
    },
  );
  String _tab = _today;
  int _weekOffset = 0;
  String? _message;

  /// Frage und Antwort der KI, bis Kevin sie schließt.
  String? _answer;
  Future<void> Function()? _undo;
  Timer? _messageTimer;

  @override
  void initState() {
    super.initState();
    _lifecycle;
    widget.voice.onOutcome = _onVoice;
    _onTalkKey();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    widget.voice.onOutcome = null;
    _messageTimer?.cancel();
    super.dispose();
  }

  void _show(String message, {Future<void> Function()? undo}) {
    _messageTimer?.cancel();
    _messageTimer = Timer(const Duration(seconds: 8), _hideMessage);
    setState(() {
      _answer = null;
      _message = message;
      _undo = undo;
    });
  }

  void _offerUndo(String message) =>
      _show(message, undo: widget.actions.undoLast);

  void _hideMessage() {
    _messageTimer?.cancel();
    if (mounted) setState(() => _message = null);
  }

  void _onVoice(VoiceOutcome outcome) {
    if (!mounted) return;
    switch (outcome) {
      case VoiceDone(:final message, :final undo):
        _show(message, undo: undo);
      case VoiceAnswer(:final question, :final answer):
        _hideMessage();
        setState(() => _answer = '$question\n\n$answer');
      case VoiceNotFound(:final message):
        _show(message);
      case VoiceUnclear(:final text):
        _edit(title: text);
    }
  }

  /// Erster Druck nimmt auf, der zweite schickt ab.
  Future<void> _onTalkKey() async {
    if (!await widget.takeTalkKey() || !mounted) return;
    switch (widget.voice.state) {
      case VoiceState.recording:
        await widget.voice.finishRecording();
      case VoiceState.working:
        break;
      case VoiceState.ready || VoiceState.offline:
        await _onMic();
    }
  }

  Future<void> _onMic() async {
    // Vor dem Sprechen prüfen, sonst ist der Satz weg, wenn der Server fehlt.
    await widget.voice.check();
    if (!mounted) return;
    if (widget.voice.state == VoiceState.offline) {
      _show(widget.voice.hint);
    } else {
      await widget.voice.startRecording();
    }
  }

  Future<void> _readToday() async {
    final open = await widget.actions.occurrencesOn(widget.today());
    await widget.voice.speak(todayText(open));
  }

  Future<void> _toggle(Occurrence o) async {
    const source = 'tipp';
    if (o.done) {
      await widget.actions.uncompleteEntry(o.entry.id, o.day, source: source);
    } else {
      final fields = widget.plugins.completionFields(o);
      final value = fields.isEmpty
          ? const <String, Object?>{}
          : await Navigator.push<Map<String, Object?>>(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    CompletionPage(title: o.entry.title, fields: fields),
              ),
            );
      if (value == null) return;
      await widget.actions.completeEntry(
        o.entry.id,
        o.day,
        source: source,
        value: value,
      );
    }
    if (mounted) {
      _offerUndo('${o.done ? 'Wieder offen' : 'Erledigt'}: ${o.entry.title}');
    }
  }

  Future<void> _edit({Occurrence? occurrence, String? title}) async {
    final message = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => EditPage(
          actions: widget.actions,
          day: widget.today(),
          occurrence: occurrence,
          title: title,
        ),
      ),
    );
    if (message != null && mounted) _offerUndo(message);
  }

  @override
  Widget build(BuildContext context) {
    final today = widget.today();
    final monday = today.addDays(1 - today.weekday + 7 * _weekOffset);
    final pluginTabs = {
      for (final plugin in widget.plugins.active)
        plugin.name: ?plugin.buildTab(widget.plugins.contextFor(plugin)),
    };
    DayList days(List<Day> days) => DayList(
      key: ValueKey(_tab),
      actions: widget.actions,
      days: days,
      today: today,
      onToggle: _toggle,
      onOpen: (o) => _edit(occurrence: o),
    );
    final voice = widget.voice.state;
    return Scaffold(
      appBar: AppBar(
        title: Text(_tab),
        actions: [
          if (_tab == _week) ...[
            IconButton(
              tooltip: 'Vorige Woche',
              onPressed: () => setState(() => _weekOffset--),
              icon: const Icon(Icons.chevron_left),
            ),
            IconButton(
              tooltip: 'Nächste Woche',
              onPressed: () => setState(() => _weekOffset++),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
          if (_tab == _today && voice != VoiceState.offline)
            IconButton(
              tooltip: 'Heute vorlesen',
              onPressed: _readToday,
              icon: const Icon(Icons.volume_up),
            ),
          IconButton(
            tooltip: 'Einsprechen',
            onPressed: _onMic,
            color: voice == VoiceState.offline
                ? AppColors.textSoft
                : AppColors.accent,
            icon: const Icon(Icons.mic),
          ),
          IconButton(
            tooltip: 'Neuer Eintrag',
            onPressed: () => _edit(),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: switch (_tab) {
        _today => days([today]),
        _week => days([for (var i = 0; i < 7; i++) monday.addDays(i)]),
        _settings => SettingsPage(
          plugins: widget.plugins,
          voice: widget.voice,
          todoInbox: widget.todoInbox,
          onExport: widget.onExport,
          onAddWidget: widget.onAddWidget,
          onOpenPlan: widget.onOpenPlan,
          actions: widget.actions,
        ),
        _ => pluginTabs[_tab]!,
      },
      bottomNavigationBar: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (voice == VoiceState.recording)
              _bar('Ich höre zu ...', [
                ('Abbrechen', widget.voice.cancelRecording),
                ('Fertig', widget.voice.finishRecording),
              ])
            else if (voice == VoiceState.working)
              _bar('Moment ...', const [])
            else if (_answer case final answer?)
              _bar(answer, [
                (
                  'Schließen',
                  () {
                    setState(() => _answer = null);
                    widget.voice.stopSpeaking();
                  },
                ),
              ])
            else if (_message case final message?)
              _bar(message, [
                if (_undo case final undo?)
                  (
                    'Rückgängig',
                    () {
                      _hideMessage();
                      undo();
                    },
                  ),
              ]),
            Row(
              children: [
                for (final tab in [_today, _week, ...pluginTabs.keys])
                  Expanded(child: _tabButton(tab, Text(tab, maxLines: 1))),
                SizedBox(
                  width: 64,
                  child: _tabButton(
                    _settings,
                    const Icon(Icons.settings, semanticLabel: _settings),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _bar(String message, List<(String, VoidCallback)> buttons) =>
      Container(
        color: AppColors.line,
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Row(
          spacing: 8,
          children: [
            Expanded(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.4,
                ),
                child: SingleChildScrollView(
                  child: Semantics(liveRegion: true, child: Text(message)),
                ),
              ),
            ),
            for (final (label, onPressed) in buttons)
              TextButton(onPressed: onPressed, child: Text(label)),
          ],
        ),
      );

  Widget _tabButton(String tab, Widget child) {
    final selected = tab == _tab;
    final color = selected ? AppColors.accent : AppColors.textSoft;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: () => setState(() {
          _tab = tab;
          _weekOffset = 0;
        }),
        child: Container(
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.surface,
            border: Border(
              top: BorderSide(
                width: 2,
                color: selected ? AppColors.accent : AppColors.line,
              ),
            ),
          ),
          child: IconTheme.merge(
            data: IconThemeData(color: color),
            child: DefaultTextStyle.merge(
              style: TextStyle(fontSize: 15, color: color),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
