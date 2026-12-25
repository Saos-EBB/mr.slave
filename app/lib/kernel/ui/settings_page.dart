import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({required this.onExport, super.key});

  final Future<bool> Function() onExport;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  String? _status;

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
