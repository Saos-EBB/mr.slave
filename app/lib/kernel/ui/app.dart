import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../actions.dart';
import '../day.dart';
import '../entry.dart';
import 'day_list.dart';
import 'edit_page.dart';
import 'settings_page.dart';
import 'theme.dart';

class MiniclawApp extends StatelessWidget {
  const MiniclawApp({
    required this.actions,
    required this.onExport,
    this.today = Day.today,
    super.key,
  });

  final EntryActions actions;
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
    home: _Home(actions: actions, onExport: onExport, today: today),
  );
}

class _Home extends StatefulWidget {
  const _Home({
    required this.actions,
    required this.onExport,
    required this.today,
  });

  final EntryActions actions;
  final Future<bool> Function() onExport;
  final Day Function() today;

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  static const _tabs = ['Heute', 'Woche', 'Einstellungen'];

  // Beim Zurückkommen kann ein neuer Tag sein.
  late final _lifecycle = AppLifecycleListener(
    onResume: () {
      setState(() {});
      widget.actions.reload();
    },
  );
  int _tab = 0;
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
    final act = o.done
        ? widget.actions.uncompleteEntry
        : widget.actions.completeEntry;
    await act(o.entry.id, o.day, source: 'tipp');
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
        title: Text(_tabs[_tab]),
        actions: [
          if (_tab == 1) ...[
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
        0 => days([today]),
        1 => days([for (var i = 0; i < 7; i++) monday.addDays(i)]),
        _ => SettingsPage(onExport: widget.onExport),
      },
      bottomNavigationBar: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_undoMessage case final message?) _undoBar(message),
            Row(
              children: [
                for (final (i, label) in _tabs.indexed)
                  Expanded(child: _tabButton(i, label)),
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

  Widget _tabButton(int index, String label) {
    final selected = index == _tab;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: () => setState(() {
          _tab = index;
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
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 15,
              color: selected ? AppColors.accent : AppColors.textSoft,
            ),
          ),
        ),
      ),
    );
  }
}
