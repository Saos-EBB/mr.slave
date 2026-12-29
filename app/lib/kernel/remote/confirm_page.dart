import 'package:material_ui/material_ui.dart';

import '../ui/theme.dart';
import '../voice/voice.dart';
import 'desktop_link.dart';

/// Das OK am Desktop. Danach führt das Handy den Befehl sofort aus. Gibt beim
/// Schließen die Meldung zurück.
class ConfirmPage extends StatefulWidget {
  const ConfirmPage.message({
    required this.link,
    required this.name,
    required this.number,
    required String this.text,
    super.key,
  }) : isGroup = false;

  /// Als Antwort auf die Benachrichtigung, eine Nummer gibt es nicht.
  const ConfirmPage.group({required this.link, required this.name, super.key})
    : number = '',
      text = '',
      isGroup = true;

  const ConfirmPage.call({
    required this.link,
    required this.name,
    required this.number,
    super.key,
  }) : text = null,
       isGroup = false;

  final DesktopLink link;
  final String name;
  final String number;

  final bool isGroup;

  /// `null` heißt Anruf.
  final String? text;

  @override
  State<ConfirmPage> createState() => _ConfirmPageState();
}

class _ConfirmPageState extends State<ConfirmPage> {
  late final _text = TextEditingController(text: widget.text);
  String? _error;
  String? _id;
  String? _status;
  bool _busy = false;

  bool get _isCall => widget.text == null;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final text = _text.text.trim();
    if (_busy || (!_isCall && text.isEmpty)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.link.call(
        _isCall ? 'call' : 'whatsApp',
        {
          'name': widget.name,
          'number': widget.number,
          if (!_isCall) 'text': text,
          if (widget.isGroup) 'group': true,
        },
        onStatus: (id, status) {
          if (mounted) {
            setState(() {
              _id = id;
              _status = status;
            });
          }
        },
      );
      if (mounted) {
        Navigator.pop(
          context,
          _isCall
              ? 'Handy ruft ${widget.name} an'
              : 'Gesendet an ${widget.name}',
        );
      }
      return;
    } on VoiceException catch (e) {
      _error = e.message;
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _id = null;
        _status = null;
      });
    }
  }

  Future<void> _cancel(String id) async {
    try {
      await widget.link.cancel(id);
    } on VoiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // Sonst wüsste niemand mehr, dass noch eine Nachricht wartet.
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !_busy,
        title: Text('${_isCall ? 'Anrufen' : 'WhatsApp an'}: ${widget.name}'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            widget.isGroup ? 'Gruppe' : widget.number,
            style: const TextStyle(color: AppColors.textSoft),
          ),
          const SizedBox(height: 16),
          if (!_isCall)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: TextField(
                controller: _text,
                enabled: !_busy,
                autofocus: true,
                minLines: 3,
                maxLines: 10,
                decoration: const InputDecoration(labelText: 'Nachricht'),
              ),
            ),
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
          if (_busy)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Semantics(
                liveRegion: true,
                child: Text(switch (_status) {
                  'waiting' =>
                    'Das Handy ist gesperrt. Sobald du es entsperrst, geht '
                        'die Nachricht raus.',
                  'sending' => 'Wird gesendet ...',
                  _ => 'Warte aufs Handy ...',
                }),
              ),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!_busy)
                OutlinedButton(
                  autofocus: _isCall,
                  onPressed: _confirm,
                  child: Text(_isCall ? 'Jetzt anrufen' : 'Jetzt senden'),
                ),
              if (_id case final id? when _status != 'sending')
                OutlinedButton(
                  onPressed: () => _cancel(id),
                  child: const Text('Abbrechen'),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}
