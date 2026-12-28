import 'package:material_ui/material_ui.dart';

import '../remote/desktop_link.dart';
import 'theme.dart';

/// Am Desktop tippt man, was man am Handy spricht. Darüber steht, ob das Handy
/// da ist.
class CommandLine extends StatefulWidget {
  const CommandLine({
    required this.link,
    required this.busy,
    required this.onSubmit,
    super.key,
  });

  final DesktopLink link;
  final bool busy;
  final Future<void> Function(String text) onSubmit;

  @override
  State<CommandLine> createState() => _CommandLineState();
}

class _CommandLineState extends State<CommandLine> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit(String text) {
    _focus.requestFocus();
    if (text.trim().isEmpty || widget.busy) return;
    _text.clear();
    widget.onSubmit(text.trim());
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        ListenableBuilder(
          listenable: widget.link,
          builder: (context, _) {
            final DesktopLink(:isOnline, :pending, :error) = widget.link;
            final waiting = pending == 1
                ? '1 Änderung wartet'
                : '$pending Änderungen warten';
            return Text(
              [
                isOnline ? 'Handy verbunden' : 'Handy nicht erreichbar',
                if (pending > 0) waiting,
                ?error,
              ].join(' · '),
              style: TextStyle(
                fontSize: 15,
                color: error != null
                    ? AppColors.error
                    : isOnline
                    ? AppColors.done
                    : AppColors.textSoft,
              ),
            );
          },
        ),
        TextField(
          controller: _text,
          focusNode: _focus,
          autofocus: true,
          onSubmitted: _submit,
          decoration: const InputDecoration(
            labelText: 'Befehl',
            hintText: 'schreib Mama ich komme um 8',
          ),
        ),
      ],
    ),
  );
}
