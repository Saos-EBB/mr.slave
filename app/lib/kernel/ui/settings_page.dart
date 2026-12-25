import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../plugin/plugin_host.dart';
import '../voice/voice.dart';
import '../voice/voice_controller.dart';
import 'widgets.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    required this.plugins,
    required this.voice,
    required this.onExport,
    required this.onAddWidget,
    super.key,
  });

  final PluginHost plugins;
  final VoiceController voice;
  final Future<bool> Function() onExport;
  final VoidCallback onAddWidget;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const _heading = TextStyle(fontWeight: FontWeight.bold);

  String? _status;
  String? _voiceStatus;
  late final _url = TextEditingController(text: widget.voice.url);
  late final _token = TextEditingController(text: widget.voice.token);

  @override
  void dispose() {
    _url.dispose();
    _token.dispose();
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

  Future<void> _export() async {
    String status;
    try {
      status = await widget.onExport() ? 'Gespeichert' : 'Abgebrochen';
    } on PlatformException catch (e) {
      status = 'Export fehlgeschlagen: ${e.message}';
    }
    if (mounted) setState(() => _status = status);
  }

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
      const SizedBox(height: 32),
      const Text('Startbildschirm', style: _heading),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: widget.onAddWidget,
        child: const Text('Widget hinzufügen'),
      ),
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
      const SizedBox(height: 32),
      const Text('Daten', style: _heading),
      const SizedBox(height: 8),
      const Text(
        'Deine Daten liegen nur auf diesem Handy. Der Export speichert eine '
        'Kopie der Datenbank.',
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
