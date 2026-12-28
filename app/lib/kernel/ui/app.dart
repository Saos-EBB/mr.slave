import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../actions.dart';
import '../day.dart';
import '../entry.dart';
import '../plugin/plugin_host.dart';
import '../partner.dart';
import '../remote/desktop_link.dart';
import '../voice/speech.dart';
import '../voice/voice_commands.dart';
import '../voice/voice_controller.dart';
import 'command_line.dart';
import 'completion_page.dart';
import 'day_list.dart';
import 'edit_page.dart';
import 'labels.dart';
import 'month_grid.dart';
import 'settings_page.dart';
import 'theme.dart';

class MiniclawApp extends StatelessWidget {
  const MiniclawApp({
    required this.actions,
    required this.plugins,
    required this.voice,
    required this.partner,
    required this.onExport,
    required this.onAddWidget,
    required this.onOpenPlan,
    required this.takeTalkKey,
    this.today = Day.today,
    this.desktop,
    super.key,
  });

  final EntryActions actions;
  final PluginHost plugins;
  final VoiceController voice;
  final Partner partner;
  final Future<bool> Function() onExport;
  final VoidCallback onAddWidget;
  final Future<String?> Function() onOpenPlan;
  final Future<bool> Function() takeTalkKey;
  final Day Function() today;

  /// Verbindung zum Handy, nur am Desktop.
  final DesktopLink? desktop;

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
    builder: (context, child) => MediaQuery.withClampedTextScaling(
      minScaleFactor: 1,
      child: desktop == null ? child! : _EscapeGoesBack(child: child!),
    ),
    home: ListenableBuilder(
      listenable: Listenable.merge([plugins, voice]),
      builder: (context, _) => _Home(
        actions: actions,
        plugins: plugins,
        voice: voice,
        partner: partner,
        onExport: onExport,
        onAddWidget: onAddWidget,
        onOpenPlan: onOpenPlan,
        takeTalkKey: takeTalkKey,
        today: today,
        desktop: desktop,
      ),
    ),
  );
}

/// Esc schließt die Seite und auf der ersten das Fenster, wie bei den anderen
/// Kacheln am Desktop.
class _EscapeGoesBack extends StatelessWidget {
  const _EscapeGoesBack({required this.child});

  /// Der Navigator der App.
  final Widget child;

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.escape): () async {
        final page = FocusManager.instance.primaryFocus?.context;
        final navigator = page == null ? null : Navigator.maybeOf(page);
        if (!(await navigator?.maybePop() ?? false)) {
          await SystemNavigator.pop();
        }
      },
    },
    child: child,
  );
}

class _Home extends StatefulWidget {
  const _Home({
    required this.actions,
    required this.plugins,
    required this.voice,
    required this.partner,
    required this.onExport,
    required this.onAddWidget,
    required this.onOpenPlan,
    required this.takeTalkKey,
    required this.today,
    required this.desktop,
  });

  final EntryActions actions;
  final PluginHost plugins;
  final VoiceController voice;
  final Partner partner;
  final Future<bool> Function() onExport;
  final VoidCallback onAddWidget;
  final Future<String?> Function() onOpenPlan;
  final Future<bool> Function() takeTalkKey;
  final Day Function() today;
  final DesktopLink? desktop;

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  static const _today = 'Heute';
  static const _calendar = 'Kalender';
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

  /// Ausgewählter Tag im Kalender, `null` ist heute.
  Day? _selected;
  String? _message;

  /// Frage und Antwort der KI, bis Kevin sie schließt.
  String? _answer;
  Future<void> Function()? _undo;

  /// Was Whisper zur Meldung oder Antwort geschrieben hat, `null` nach Tippen.
  String? _heard;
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

  void _show(String message, {Future<void> Function()? undo, String? heard}) {
    _messageTimer?.cancel();
    _messageTimer = Timer(const Duration(seconds: 8), _hideMessage);
    setState(() {
      _answer = null;
      _message = message;
      _undo = undo;
      _heard = heard;
    });
  }

  void _offerUndo(String message) =>
      _show(message, undo: widget.actions.undoLast);

  void _hideMessage() {
    _messageTimer?.cancel();
    if (mounted) setState(() => _message = null);
  }

  void _onVoice(VoiceOutcome outcome, String? heard) {
    if (!mounted) return;
    switch (outcome) {
      case VoiceDone(:final message, :final undo, :final unclear, :final page):
        _show(message, undo: undo, heard: heard);
        if (unclear != null) _edit(title: unclear, heard: unclear);
        if (page != null) _open(page);
      case VoiceAnswer(:final question, :final answer, :final details):
        _hideMessage();
        setState(() {
          _answer = [question, answer, ?details].join('\n\n');
          _undo = null;
          _heard = heard;
        });
      case VoiceNotFound(:final message):
        _show(message, heard: heard);
      case VoiceUnclear(:final text):
        _edit(title: text, heard: heard);
    }
  }

  Future<void> _open(Widget page) async {
    final message = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => page),
    );
    // Wer die Seite schließt, will auch nichts mehr davon hören.
    unawaited(widget.voice.stopSpeaking());
    if (message != null && mounted) _show(message);
  }

  /// Nimmt das falsch Verstandene zurück und führt aus, was gemeint war.
  Future<void> _correct(String heard, {Future<void> Function()? undo}) async {
    final corrector = widget.plugins.corrector;
    if (corrector == null) return;
    widget.voice.stopSpeaking();
    final meant = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => corrector.buildCorrection(heard)),
    );
    if (meant == null || !mounted) return;
    _hideMessage();
    setState(() => _answer = null);
    await undo?.call();
    await widget.voice.retry(meant);
  }

  /// Knopf für die Leiste unten.
  List<(String, VoidCallback)> _misheard() => [
    if (_heard case final heard? when widget.plugins.corrector != null)
      ('Falsch verstanden', () => _correct(heard, undo: _undo)),
  ];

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
    if (await widget.voice.maySpeak(asked: true)) {
      await widget.voice.speak(todayText(open));
    } else if (mounted) {
      _show(todayText(open));
    }
  }

  /// Im aktuellen Monat ist heute ausgewählt, sonst der Erste.
  void _showMonth(Day first) => setState(
    () => _selected = first == widget.today().firstOfMonth ? null : first,
  );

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

  Future<void> _edit({
    Occurrence? occurrence,
    String? title,
    String? heard,
  }) async {
    final message = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => EditPage(
          actions: widget.actions,
          // Ein neuer Eintrag landet am Tag, der im Kalender ausgewählt ist.
          day: _selected ?? widget.today(),
          occurrence: occurrence,
          title: title,
          onMisheard: heard == null || widget.plugins.corrector == null
              ? null
              : () {
                  Navigator.pop(context);
                  _correct(heard);
                },
        ),
      ),
    );
    if (message != null && mounted) _offerUndo(message);
  }

  @override
  Widget build(BuildContext context) {
    final today = widget.today();
    final selected = _selected ?? today;
    final pluginTabs = {
      for (final plugin in widget.plugins.active)
        plugin.name: ?plugin.buildTab(widget.plugins.contextFor(plugin)),
    };
    DayList entries(Day day, {Widget? header}) => DayList(
      key: ValueKey(_tab),
      actions: widget.actions,
      header: header,
      days: [day],
      today: today,
      onToggle: _toggle,
      onOpen: (o) => _edit(occurrence: o),
    );
    final voice = widget.voice.state;
    return Scaffold(
      appBar: AppBar(
        title: Text(_tab == _calendar ? monthLabel(selected) : _tab),
        actions: [
          if (_tab == _calendar) ...[
            IconButton(
              tooltip: 'Voriger Monat',
              onPressed: () => _showMonth(selected.addMonths(-1)),
              icon: const Icon(Icons.chevron_left),
            ),
            IconButton(
              tooltip: 'Nächster Monat',
              onPressed: () => _showMonth(selected.addMonths(1)),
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
        _today => entries(today),
        _calendar => entries(
          selected,
          header: MonthGrid(
            actions: widget.actions,
            selected: selected,
            today: today,
            onSelect: (day) => setState(() => _selected = day),
          ),
        ),
        _settings => SettingsPage(
          plugins: widget.plugins,
          voice: widget.voice,
          partner: widget.partner,
          onExport: widget.onExport,
          onAddWidget: widget.onAddWidget,
          onOpenPlan: widget.onOpenPlan,
          actions: widget.actions,
          isDesktop: widget.desktop != null,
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
                ..._misheard(),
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
                ..._misheard(),
                if (_undo case final undo?)
                  (
                    'Rückgängig',
                    () {
                      _hideMessage();
                      undo();
                    },
                  ),
              ]),
            if (widget.desktop case final link?)
              CommandLine(
                link: link,
                busy: voice == VoiceState.working,
                onSubmit: widget.voice.retry,
              ),
            Row(
              children: [
                for (final tab in [_today, _calendar, ...pluginTabs.keys])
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

  Widget _bar(String message, List<(String, VoidCallback)> buttons) {
    final text = ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.4,
      ),
      child: SingleChildScrollView(
        child: Semantics(liveRegion: true, child: Text(message)),
      ),
    );
    final actions = [
      for (final (label, onPressed) in buttons)
        TextButton(onPressed: onPressed, child: Text(label)),
    ];
    return Container(
      color: AppColors.line,
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      // Zwei Knöpfe passen nicht neben den Text.
      child: actions.length > 1
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                text,
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  children: actions,
                ),
              ],
            )
          : Row(
              spacing: 8,
              children: [
                Expanded(child: text),
                ...actions,
              ],
            ),
    );
  }

  Widget _tabButton(String tab, Widget child) {
    final selected = tab == _tab;
    final color = selected ? AppColors.accent : AppColors.textSoft;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: () => setState(() {
          _tab = tab;
          _selected = null;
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
