import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../kernel/device/contacts.dart';
import '../../kernel/device/phone.dart';
import '../../kernel/remote/confirm_page.dart';
import '../../kernel/ui/theme.dart';
import '../../kernel/ui/widgets.dart';
import 'chat_board.dart';

const _soft = TextStyle(color: AppColors.textSoft);

class ChatsTab extends StatefulWidget {
  const ChatsTab({required this.board, required this.phone, super.key});

  final ChatBoard board;
  final Phone phone;

  @override
  State<ChatsTab> createState() => _ChatsTabState();
}

class _ChatsTabState extends State<ChatsTab> {
  String? _selected;
  bool _busy = false;

  Future<void> _answer(Chat chat) async {
    if (_busy) return;
    final link = widget.phone.direct!;
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) => messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
    var page = ConfirmPage.group(link: link, name: chat.name);
    if (!chat.isGroup) {
      setState(() => _busy = true);
      try {
        // Nur genau dieser Name, sonst ginge es an jemand anderen.
        final wanted = chat.name.trim().toLowerCase();
        final numbers = {
          for (final contact in await widget.phone.contacts())
            if (contact.name.trim().toLowerCase() == wanted)
              internationalNumber(contact.number),
        };
        if (numbers.length != 1) {
          return say(
            numbers.isEmpty
                ? 'Kein Kontakt heißt genau "${chat.name}"'
                : '"${chat.name}" hat mehrere Nummern, bitte am Handy antworten',
          );
        }
        page = ConfirmPage.message(
          link: link,
          name: chat.name,
          number: numbers.single,
          text: '',
        );
      } on PlatformException catch (e) {
        return say(e.message ?? 'Handy nicht erreichbar');
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    }
    if (!mounted) return;
    final done = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => page),
    );
    if (done != null) say(done);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.board,
    builder: (context, _) {
      final board = widget.board;
      final chats = board.chats;
      if (chats == null) {
        return Center(child: Text(board.error ?? 'Lädt ...', style: _soft));
      }
      final chat =
          chats.where((chat) => chat.title == _selected).firstOrNull ??
          chats.firstOrNull;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final problem in [?board.error, ...board.problems])
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                problem,
                style: const TextStyle(color: AppColors.error),
              ),
            ),
          if (chat == null)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Noch keine Chats. Trag sie in voice-server/chats.md ein, '
                'die Vorlage ist chats.example.md.',
              ),
            )
          else ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final option in chats)
                    Choice(
                      label: option.title,
                      selected: option.title == chat.title,
                      onTap: () => setState(() => _selected = option.title),
                    ),
                ],
              ),
            ),
            Expanded(
              child: _ChatView(
                key: ValueKey(chat.title),
                chat: chat,
                onAnswer: _busy ? null : () => _answer(chat),
              ),
            ),
          ],
        ],
      );
    },
  );
}

class _ChatView extends StatelessWidget {
  const _ChatView({required this.chat, required this.onAnswer, super.key});

  final Chat chat;
  final VoidCallback? onAnswer;

  @override
  Widget build(BuildContext context) {
    final summary = chat.summary ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.all(12),
          color: AppColors.surface,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  summary.isNotEmpty
                      ? summary
                      : chat.isBusy
                      ? 'Wird zusammengefasst ...'
                      : 'Seit 24 Stunden nichts Neues zusammengefasst',
                  style: summary.isEmpty ? _soft : null,
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton(
                onPressed: chat.lines.isEmpty ? null : onAnswer,
                child: const Text('Antworten'),
              ),
            ],
          ),
        ),
        Expanded(
          child: chat.lines.isEmpty
              ? const Center(
                  child: Text('Noch keine Nachrichten', style: _soft),
                )
              // Umgedreht: Das Neueste steht unten und ist gleich zu sehen.
              : ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(16),
                  itemCount: chat.lines.length,
                  itemBuilder: (context, index) {
                    final line = chat.lines[chat.lines.length - 1 - index];
                    return _LineView(
                      key: ValueKey((line.time, line.sender, line.text)),
                      line: line,
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _LineView extends StatefulWidget {
  const _LineView({required this.line, super.key});

  final ChatLine line;

  @override
  State<_LineView> createState() => _LineViewState();
}

class _LineViewState extends State<_LineView> {
  bool _isOpen = false;

  @override
  Widget build(BuildContext context) {
    final line = widget.line;
    String two(int n) => '$n'.padLeft(2, '0');
    final time =
        '${line.time.day}.${line.time.month}. '
        '${two(line.time.hour)}:${two(line.time.minute)}';
    final text = line.short ?? line.spoken;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$time  ${line.sender}', style: _soft),
          SelectableText(
            !line.isVoice
                ? line.text
                : text == null
                ? '${line.text} (noch nicht aufgeschrieben)'
                : '🎤 $text',
          ),
          if (line.short != null) ...[
            TextButton(
              onPressed: () => setState(() => _isOpen = !_isOpen),
              child: Text(_isOpen ? 'Weniger' : 'Ganzer Text'),
            ),
            if (_isOpen) SelectableText(line.spoken!, style: _soft),
          ],
        ],
      ),
    );
  }
}
