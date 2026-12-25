import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../actions.dart';
import '../day.dart';
import '../entry.dart';
import '../plugin/plugin_host.dart';
import 'completion_page.dart';
import 'day_list.dart';
import 'edit_page.dart';
import 'settings_page.dart';
import 'theme.dart';

class MiniclawApp extends StatelessWidget {
  const MiniclawApp({
    required this.actions,
    required this.plugins,
    required this.onExport,
    this.today = Day.today,
    super.key,
  });

  final EntryActions actions;
  final PluginHost plugins;
  final Future<bool> Function() onExport;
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
      listenable: plugins,
      builder: (context, _) => _Home(
        actions: actions,
        plugins: plugins,
        onExport: onExport,
        today: today,
      ),
    ),
  );
}

class _Home extends StatefulWidget {
  const _Home({
    required this.actions,
    required this.plugins,
    required this.onExport,
    required this.today,
  });

  final EntryActions actions;
  final PluginHost plugins;
  final Future<bool> Function() onExport;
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
    },
  );
  String _tab = _today;
  int _weekOffset = 0;
  String? _undoMessage;
  Timer? _undoTimer;

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _undoTimer?.cancel();
    super.dispose();
  }

  void _offerUndo(String message) {
    _undoTimer?.cancel();
    _undoTimer = Timer(const Duration(seconds: 8), _hideUndo);
    setState(() => _undoMessage = message);
  }

  void _hideUndo() {
    _undoTimer?.cancel();
    if (mounted) setState(() => _undoMessage = null);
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

  Future<void> _edit([Occurrence? occurrence]) async {
    final message = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => EditPage(
          actions: widget.actions,
          day: widget.today(),
          occurrence: occurrence,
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
      onOpen: _edit,
    );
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
          IconButton(
            tooltip: 'Neuer Eintrag',
            onPressed: _edit,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: switch (_tab) {
        _today => days([today]),
        _week => days([for (var i = 0; i < 7; i++) monday.addDays(i)]),
        _settings => SettingsPage(
          plugins: widget.plugins,
          onExport: widget.onExport,
        ),
        _ => pluginTabs[_tab]!,
      },
      bottomNavigationBar: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_undoMessage case final message?) _undoBar(message),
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

  Widget _undoBar(String message) => Container(
    color: AppColors.line,
    padding: const EdgeInsets.only(left: 16),
    child: Row(
      children: [
        Expanded(child: Semantics(liveRegion: true, child: Text(message))),
        TextButton(
          onPressed: () async {
            _hideUndo();
            await widget.actions.undoLast();
          },
          child: const Text('Rückgängig'),
        ),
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
