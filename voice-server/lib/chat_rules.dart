import 'dart:io';

/// Wie ein Chat am Desktop behandelt wird, aus `chats.md`.
class ChatRule {
  const ChatRule({
    required this.title,
    required this.chat,
    required this.alert,
    required this.digest,
    required this.voice,
    required this.keep,
    required this.important,
  });

  /// Überschrift in der Datei.
  final String title;

  /// Name der Person oder Gruppe in WhatsApp.
  final String chat;
  final Alert alert;

  /// Minuten nach Mitternacht, `null`: keine tägliche Zusammenfassung.
  final int? digest;

  /// Ab dieser Länge wird eine Sprachnachricht zusammengefasst. `null`: nie.
  final Duration? voice;
  final Duration keep;

  /// Geht als Anweisung ans Sprachmodell.
  final String important;

  /// "~Name" hat sich ein Unbekannter selbst gegeben.
  bool matches(String name) =>
      !name.trim().startsWith('~') && plainName(name) == plainName(chat);
}

/// Wann eine neue Nachricht am Desktop gemeldet wird.
enum Alert { always, mention, never }

/// Herzen und Satzzeichen im Namen stören nicht.
String plainName(String name) {
  final plain = name.toLowerCase().replaceAll(
    RegExp(r'[^\p{L}\p{N}]', unicode: true),
    '',
  );
  return plain.isEmpty ? name.trim() : plain;
}

class ChatRules {
  const ChatRules(this.rules, this.names, this.problems);

  static const none = ChatRules([], [], []);

  final List<ChatRule> rules;

  /// Worauf "wenn mein Name fällt" hört.
  final List<String> names;

  /// Zeilen, die niemand versteht. Stehen am Desktop, statt still zu fehlen.
  final List<String> problems;

  ChatRule? find(String chat) =>
      rules.where((rule) => rule.matches(chat)).firstOrNull;

  bool mentionsMe(String text) => names.any(
    (name) => RegExp(
      '(?<![\\p{L}\\p{N}])${RegExp.escape(name)}(?![\\p{L}\\p{N}])',
      caseSensitive: false,
      unicode: true,
    ).hasMatch(text),
  );

  static ChatRules parse(String markdown) {
    final problems = <String>[];
    final general = <String, String>{};
    final sections = <(String, Map<String, String>)>[];
    Map<String, String>? open;
    // Kommentare dürfen über mehrere Zeilen gehen.
    final text = markdown.replaceAll(RegExp('<!--.*?-->', dotAll: true), '');
    for (final line in text.split('\n').map((line) => line.trim())) {
      if (RegExp(r'^#+\s*(.+)$').firstMatch(line) case final heading?) {
        final title = heading[1]!;
        if (title.toLowerCase() == 'alle') {
          open = general;
        } else {
          sections.add((title, open = {}));
        }
        continue;
      }
      final entry = RegExp(r'^[-*]\s*([^:]+?)\s*:\s*(.*)$').firstMatch(line);
      if (entry == null) {
        if (line.startsWith(RegExp('[-*]'))) problems.add(line);
        continue;
      }
      final key = entry[1]!.toLowerCase();
      if (open == null || !_keys.contains(key)) {
        problems.add(line);
      } else if (entry[2]!.isNotEmpty) {
        open[key] = entry[2]!;
      }
    }

    final rules = <ChatRule>[];
    for (final (title, own) in sections) {
      final values = {...general, ...own};
      final chat = own['chat'] ?? title;
      // Der Platzhalter aus der Vorlage.
      if (chat.startsWith('<') && chat.endsWith('>') && chat.length > 3) {
        problems.add('$title: Name bei "Chat" fehlt noch');
        continue;
      }
      if (rules.any((rule) => rule.matches(chat))) {
        problems.add('$title: "$chat" steht doppelt da');
        continue;
      }
      T read<T>(String key, T fallback, T? Function(String value) parse) {
        final value = values[key];
        if (value == null) return fallback;
        final parsed = parse(value.toLowerCase());
        if (parsed != null) return parsed;
        final problem = '$title: "$key: $value" verstehe ich nicht';
        problems.add(problem);
        return fallback;
      }

      final show = read('zeigen', const (Alert.never, null), _show);
      final voice = read('sprachnachrichten', const (_voiceFrom,), _voice);
      rules.add(
        ChatRule(
          title: title,
          chat: chat,
          alert: show.$1,
          digest: show.$2,
          voice: voice.$1,
          keep: read('aufheben', const Duration(days: 90), _keep),
          important: values['wichtig'] ?? '',
        ),
      );
    }
    final names = [
      for (final name in (general['mein name'] ?? '').split(','))
        if (name.trim().isNotEmpty) name.trim(),
    ];
    if (names.isEmpty && rules.any((rule) => rule.alert == Alert.mention)) {
      problems.add('Bei "Alle" fehlt "Mein Name"');
    }
    return ChatRules(rules, names, problems);
  }

  static const _keys = {
    'chat',
    'zeigen',
    'sprachnachrichten',
    'aufheben',
    'wichtig',
    'mein name',
  };
  static const _voiceFrom = Duration(seconds: 20);
  static const _evening = 20 * 60;

  static (Alert, int?)? _show(String value) {
    final alert = !value.contains('sofort')
        ? Alert.never
        : value.contains('name')
        ? Alert.mention
        : Alert.always;
    final time = RegExp(r'\b(\d{1,2})(?::(\d\d))?(?: ?uhr)?\b')
        .firstMatch(value);
    final wantsDigest = value.contains(RegExp('zusammen|abend|täglich'));
    if (alert == Alert.never &&
        !wantsDigest &&
        !value.contains(RegExp(r'\b(?:nie|nicht|nur im tab)\b'))) {
      return null;
    }
    if (!wantsDigest) return (alert, null);
    if (time == null) return (alert, _evening);
    final minutes = int.parse(time[1]!) * 60 + int.parse(time[2] ?? '0');
    return minutes < 24 * 60 ? (alert, minutes) : null;
  }

  /// In einem Record, weil `null` schon "nicht verstanden" heißt.
  static (Duration?,)? _voice(String value) {
    if (value.contains('zusammen')) {
      final seconds = RegExp(r'(\d+) ?s').firstMatch(value)?[1];
      return (
        seconds == null ? _voiceFrom : Duration(seconds: int.parse(seconds)),
      );
    }
    return value.contains('ganz') ? const (null,) : null;
  }

  static Duration? _keep(String value) {
    final days = RegExp(r'^(\d{1,4}) ?tage?$').firstMatch(value.trim())?[1];
    return days == null || int.parse(days) == 0
        ? null
        : Duration(days: int.parse(days));
  }
}

/// Liest `chats.md` neu, sobald sie sich geändert hat.
class ChatRulesFile {
  ChatRulesFile(this._file);

  final File _file;
  DateTime? _read;
  ChatRules _rules = ChatRules.none;

  ChatRules get current {
    final stat = _file.statSync();
    if (stat.type == FileSystemEntityType.notFound) return ChatRules.none;
    if (stat.modified != _read) {
      _rules = ChatRules.parse(_file.readAsStringSync());
      _read = stat.modified;
    }
    return _rules;
  }
}
