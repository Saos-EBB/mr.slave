import 'package:flutter/widgets.dart';

import '../../kernel/device/phone.dart';
import '../../kernel/plugin/plugin.dart';
import 'chat_board.dart';
import 'chats_tab.dart';

/// Ausgewählte WhatsApp-Chats am Desktop. Welche, steht in `chats.md`.
class ChatsPlugin extends MiniclawPlugin {
  ChatsPlugin(this.board, this.phone);

  final ChatBoard board;
  final Phone phone;

  @override
  String get id => 'chats';

  @override
  String get name => 'Chats';

  @override
  Widget buildTab(PluginContext context) =>
      ChatsTab(board: board, phone: phone);
}
