import 'kernel/laptop/job_board.dart';
import 'kernel/device/phone.dart';
import 'kernel/partner.dart';
import 'kernel/plugin/plugin.dart';
import 'kernel/voice/voice_controller.dart';
import 'plugins/claude/claude_plugin.dart';
import 'plugins/commands/commands.dart';
import 'plugins/commands/commands_plugin.dart';
import 'plugins/glossary/glossary.dart';
import 'plugins/glossary/glossary_plugin.dart';
import 'plugins/messages/messages_plugin.dart';
import 'plugins/messages/voice_notes.dart';
import 'plugins/music/music_plugin.dart';
import 'plugins/phone/phone_plugin.dart';
import 'plugins/report/report_plugin.dart';
import 'plugins/training/training_plugin.dart';

/// Alle Module, gleich am Handy und am Desktop. Die Reihenfolge zählt.
List<MiniclawPlugin> buildModules({
  required Phone phone,
  required Partner partner,
  required Glossary glossary,
  required LaptopCommands commands,
  required JobBoard board,
  required VoiceController Function() voice,
  required ReportSource others,
  VoiceNotes? voiceNotes,
}) => [
  ReportPlugin(others: others),
  TrainingPlugin(),
  // Vor Claude: "Claude, starte den Jobbot" ist der feste Befehl.
  CommandsPlugin(commands, board),
  // Vor den Nachrichten, sonst wäre "Sag Claude ..." eine.
  ClaudePlugin(board),
  // Nachrichten zuerst: In einer Nachricht darf "Timer" vorkommen.
  MessagesPlugin(
    phone: phone,
    partner: partner,
    transcribe: (audio) => voice().transcribe(audio),
    notes: voiceNotes,
  ),
  MusicPlugin(phone: phone),
  PhonePlugin(phone: phone, partner: partner),
  GlossaryPlugin(glossary),
];
