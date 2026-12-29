import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../actions.dart';
import '../plan_import.dart';
import '../plugin/plugin_host.dart';
import '../partner.dart';
import '../voice/voice.dart';
import '../voice/voice_controller.dart';
import 'synonyms_page.dart';
import 'theme.dart';
import 'widgets.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    required this.plugins,
    required this.voice,
    required this.partner,
    required this.onExport,
    required this.onAddWidget,
    required this.onOpenPlan,
    required this.actions,
    this.isDesktop = false,
    super.key,
  });

  final PluginHost plugins;
  final VoiceController voice;
  final Partner partner;
  final Future<bool> Function() onExport;
  final VoidCallback onAddWidget;
  final Future<String?> Function() onOpenPlan;
  final EntryActions actions;

  /// Dann fehlt, was nur am Handy Sinn hat.
  final bool isDesktop;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const _heading = TextStyle(fontWeight: FontWeight.bold);

  String? _status;
  String? _planStatus;
  String? _voiceStatus;
  String? _todoStatus;
  late final _url = TextEditingController(text: widget.voice.url);
  late final _sender = TextEditingController(text: widget.partner.name);
  late final _nicknames = TextEditingController(text: widget.partner.nicknames);
  late final _token = TextEditingController(text: widget.voice.token);

  @override
  void dispose() {
    _url.dispose();
    _token.dispose();
    _sender.dispose();
    _nicknames.dispose();
    super.dispose();
  }

  Future<void> _saveVoice() async {
    setState(() => _voiceStatus = 'Verbinde ...');
    String status;
    try {
      await widget.voice.configure(_url.text, _token.text);
      status = widget.voice.state == VoiceState.offline
          ? widget.voice.hint
          : 'Verbunden';
    } on VoiceException catch (e) {
      status = e.message;
    }
    if (mounted) setState(() => _voiceStatus = status);
  }

  Future<void> _saveSender() async {
    final allowed = await widget.partner.save(_sender.text, _nicknames.text);
    final name = widget.partner.name;
    final status = name.isEmpty
        ? 'Aus'
        : allowed
        ? '$name darf auf deine Liste schreiben'
        : 'Gespeichert. Schalte jetzt "miniclaw: WhatsApp" ein';
    if (mounted) setState(() => _todoStatus = status);
  }

  Future<void> _export() async {
    String status;
    try {
      status = await widget.onExport() ? 'Gespeichert' : 'Abgebrochen';
    } on PlatformException catch (e) {
      status = 'Export fehlgeschlagen: ${e.message}';
    }
    if (mounted) setState(() => _status = status);
  }

  Future<void> _importPlan() async {
    String status;
    try {
      final json = await widget.onOpenPlan();
      if (json == null) return;
      final entries = parsePlan(json);
      if (!mounted ||
          !await confirm(
            context,
            question:
                '${entries.length} Einträge einspielen? '
                'Vorhandene Einträge bleiben.',
            action: 'Einspielen',
          )) {
        return;
      }
      await widget.actions.importPlan(entries);
      status = '${entries.length} Einträge eingespielt';
    } on FormatException catch (e) {
      status = e.message;
    } on PlatformException catch (e) {
      status = 'Datei nicht lesbar: ${e.message}';
    }
    if (mounted) setState(() => _planStatus = status);
  }

  Future<void> _deleteAll() async {
    if (!await confirm(
      context,
      question:
          'Wirklich alle Einträge löschen, auch Serien? Der Trainingsverlauf '
          'bleibt.',
      action: 'Alle löschen',
    )) {
      return;
    }
    await widget.actions.deleteAllEntries(source: 'tipp');
    if (mounted) setState(() => _planStatus = 'Alle Einträge gelöscht');
  }

  /// Am Desktop kommen Adresse und Token aus dem Startskript.
  List<Widget> _voiceServer() => [
    const SizedBox(height: 32),
    const Text('Voice-Server', style: _heading),
    const SizedBox(height: 16),
    TextField(
      controller: _url,
      keyboardType: TextInputType.url,
      autocorrect: false,
      decoration: const InputDecoration(labelText: 'Adresse (https://...)'),
    ),
    const SizedBox(height: 16),
    TextField(
      controller: _token,
      obscureText: true,
      decoration: const InputDecoration(labelText: 'Token'),
    ),
    const SizedBox(height: 16),
    OutlinedButton(
      onPressed: _saveVoice,
      child: const Text('Speichern und testen'),
    ),
    if (_voiceStatus case final status?)
      Padding(padding: const EdgeInsets.only(top: 16), child: Text(status)),
  ];

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Text('Plugins', style: _heading),
      for (final plugin in widget.plugins.plugins)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            spacing: 8,
            children: [
              Expanded(child: Text(plugin.name)),
              for (final (on, label) in [(true, 'An'), (false, 'Aus')])
                Choice(
                  label: label,
                  selected: widget.plugins.isEnabled(plugin) == on,
                  onTap: () => widget.plugins.setEnabled(plugin, on),
                ),
            ],
          ),
        ),
      for (final plugin in widget.plugins.active)
        if (plugin.buildSettings() case final page?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: OutlinedButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => page),
              ),
              child: Text('${plugin.name} öffnen'),
            ),
          ),
      if (!widget.isDesktop) ...[
        const SizedBox(height: 32),
        const Text('Startbildschirm', style: _heading),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: widget.onAddWidget,
          child: const Text('Widget hinzufügen'),
        ),
      ],
      const SizedBox(height: 32),
      const Text('Stimme', style: _heading),
      const SizedBox(height: 8),
      const Text('Antworten vorlesen'),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final mode in SpeakMode.values)
            Choice(
              label: mode.label,
              selected: widget.voice.speakMode == mode,
              onTap: () => widget.voice.setSpeakMode(mode),
            ),
        ],
      ),
      const SizedBox(height: 8),
      Text(switch (widget.voice.speakMode) {
        SpeakMode.always => 'miniclaw spricht immer.',
        SpeakMode.headphones => 'Ohne Kopfhörer steht alles nur am Bildschirm.',
        SpeakMode.never =>
          'Nur was du ausdrücklich vorlesen lässt, wird gesprochen.',
      }, style: const TextStyle(color: AppColors.textSoft)),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => SynonymsPage(
              actions: widget.voice.commands.spokenActions,
              synonyms: widget.voice.commands.synonyms,
            ),
          ),
        ),
        child: const Text('Befehle und Synonyme'),
      ),
      if (!widget.isDesktop) ..._voiceServer(),
      const SizedBox(height: 32),
      const Text('Partner', style: _heading),
      const SizedBox(height: 8),
      const Text(
        'Schreibt dir diese Person per WhatsApp "./todo Milch kaufen", steht '
        'es auf deiner Liste. Beim Sprechen gelten die Rufnamen: "Ruf Schatz '
        'an". Ohne Namen ist beides aus.',
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _sender,
        autocorrect: false,
        decoration: const InputDecoration(
          labelText: 'Name wie in den Kontakten',
        ),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _nicknames,
        autocorrect: false,
        decoration: const InputDecoration(
          labelText: 'Rufnamen, mit Beistrich getrennt',
        ),
      ),
      const SizedBox(height: 16),
      OutlinedButton(
        onPressed: _saveSender,
        child: const Text('Person speichern'),
      ),
      if (_todoStatus case final status?)
        Padding(padding: const EdgeInsets.only(top: 16), child: Text(status)),
      const SizedBox(height: 32),
      const Text('Plan', style: _heading),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: _importPlan,
        child: const Text('Plan einspielen (JSON)'),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: _deleteAll,
        child: const Text('Alle Einträge löschen'),
      ),
      if (_planStatus case final status?)
        Padding(padding: const EdgeInsets.only(top: 16), child: Text(status)),
      const SizedBox(height: 32),
      const Text('Daten', style: _heading),
      const SizedBox(height: 8),
      Text(
        widget.isDesktop
            ? 'Deine Daten liegen am Handy, hier ist ein Spiegel davon. Der '
                  'Export speichert eine Kopie der Datenbank.'
            : 'Deine Daten liegen nur auf diesem Handy und als Spiegel am '
                  'eigenen Desktop. Der Export speichert eine Kopie der '
                  'Datenbank.',
      ),
      const SizedBox(height: 16),
      OutlinedButton(
        onPressed: _export,
        child: const Text('Datenbank exportieren'),
      ),
      if (_status case final status?)
        Padding(padding: const EdgeInsets.only(top: 16), child: Text(status)),
    ],
  );
}
