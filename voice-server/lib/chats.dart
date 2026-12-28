import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'chat_rules.dart';
import 'llm.dart';

/// Zeigt eine Meldung am Desktop. [replaces] ist die Nummer einer früheren.
typedef Notify = Future<int?> Function(
  String title,
  String text, {
  int? replaces,
});

class ChatMessage {
  ChatMessage({
    required this.chat,
    required this.isGroup,
    required this.sender,
    required this.text,
    required this.time,
    this.spoken,
    this.short,
    this.inDigest = false,
  });

  ChatMessage.fromJson(Map<String, Object?> json)
    : this(
        chat: json['chat']! as String,
        isGroup: json['group']! as bool,
        sender: json['sender']! as String,
        text: json['text']! as String,
        time: DateTime.fromMillisecondsSinceEpoch(json['time']! as int),
        spoken: json['spoken'] as String?,
        short: json['short'] as String?,
        inDigest: json['inDigest'] == true,
      );

  /// Name in WhatsApp.
  final String chat;
  final bool isGroup;
  final String sender;
  final String text;
  final DateTime time;

  /// Was in der Sprachnachricht gesagt wurde.
  String? spoken;

  /// Zusammenfassung einer langen Sprachnachricht.
  String? short;

  /// Kam schon in einer täglichen Zusammenfassung vor.
  bool inDigest;

  /// Nummer der Meldung, solange der Server läuft.
  int? notice;

  static final _voice = RegExp(
    r'^(?:🎤|(?:Sprachnachricht|Voice message)\b)(?:\D*(\d+):(\d\d))?',
    caseSensitive: false,
    unicode: true,
  );

  bool get isVoice => _voice.hasMatch(text);

  /// Steht nicht immer dabei.
  Duration? get length => switch (_voice.firstMatch(text)) {
    final m? when m[1] != null => Duration(
      minutes: int.parse(m[1]!),
      seconds: int.parse(m[2]!),
    ),
    _ => null,
  };

  String get key => '${time.millisecondsSinceEpoch} $sender $text';

  /// Das Kürzeste, was alles Wichtige sagt.
  String get brief => short ?? spoken ?? text;

  Map<String, Object?> toJson() => {
    'chat': chat,
    'group': isGroup,
    'sender': sender,
    'text': text,
    'time': time.millisecondsSinceEpoch,
    'spoken': spoken,
    'short': short,
    'inDigest': inDigest,
  };
}

class _Summary {
  _Summary(this.of, this.text);

  /// Die letzte Nachricht darin und wie viel davon schon Text war.
  final String of;
  final String text;
}

/// Die Chats aus `chats.md`. Alles andere, was das Handy schickt, wird weder
/// gespeichert noch gezeigt.
class Chats {
  Chats._(
    this._rules,
    this._folder,
    this._llm,
    this._notify,
    this._now,
    this.wait,
  );

  static Future<Chats> open({
    required File rules,
    required Directory folder,
    required Notify notify,
    Llm? llm,
    DateTime Function() now = DateTime.now,
    Duration wait = const Duration(seconds: 25),
  }) async {
    final chats = Chats._(ChatRulesFile(rules), folder, llm, notify, now, wait);
    await chats._load();
    return chats;
  }

  final ChatRulesFile _rules;
  final Directory _folder;
  final Llm? _llm;
  final Notify _notify;
  final DateTime Function() _now;

  /// So lange bleibt [pull] offen, wenn es nichts Neues gibt.
  final Duration wait;

  static const _window = Duration(hours: 24);

  /// Das Modell fasst 4096 Token samt Anweisung und Antwort.
  static const _maxPrompt = 8000;
  static const _maxNotice = 300;

  final _messages = <String, ChatMessage>{};
  final _summaries = <String, _Summary>{};
  final _digests = <String, DateTime>{};
  final _summarizing = <String>{};
  final _shortening = <String, Future<void>>{};
  int _revision = DateTime.now().millisecondsSinceEpoch;
  var _changed = Completer<void>();
  Timer? _timer;
  Future<void> _saving = Future.value();
  Future<void> _model = Future.value();
  String _seenRules = '';

  File get _file => File('${_folder.path}/chats.json');

  Future<void> _load() async {
    await _folder.create(recursive: true);
    // Private Nachrichten: nur für diesen Benutzer lesbar.
    await Process.run('chmod', ['700', _folder.path]);
    if (!await _file.exists()) return;
    final json = jsonDecode(await _file.readAsString()) as Map<String, Object?>;
    for (final row in json['messages']! as List) {
      final message = ChatMessage.fromJson((row as Map).cast());
      _messages[message.key] = message;
    }
    for (final MapEntry(:key, :value) in (json['digests']! as Map).entries) {
      _digests[key as String] = DateTime.parse(value as String);
    }
  }

  /// Schaut jede Minute, ob eine Zusammenfassung fällig ist.
  void start() =>
      _timer ??= Timer.periodic(const Duration(minutes: 1), (_) => tick());

  void close() => _timer?.cancel();

  /// Nimmt die Nachrichten vom Handy an. Zurück kommen die Sprachnachrichten,
  /// von denen der Text noch fehlt.
  Future<List<Map<String, Object?>>> push(List<Object?> rows) async {
    final rules = _rules.current;
    final fresh = <ChatRule, List<ChatMessage>>{};
    final voices = <Map<String, Object?>>[];
    for (final row in rows.whereType<Map<String, Object?>>()) {
      final message = _read(row);
      if (message == null) continue;
      final rule = rules.find(message.chat);
      if (rule == null || _isOld(message, rule)) continue;
      final known = _messages[message.key];
      if (known == null) {
        _messages[message.key] = message;
        (fresh[rule] ??= []).add(message);
      }
      if (message.isVoice && (known ?? message).spoken == null) voices.add(row);
    }
    if (fresh.isNotEmpty) {
      _touch();
      await _save();
      for (final MapEntry(key: rule, value: messages) in fresh.entries) {
        await _alert(rules, rule, messages);
      }
    }
    return voices;
  }

  /// Das Handy hat eine Sprachnachricht aufgeschrieben.
  Future<bool> addVoice(Map<String, Object?> row, String spoken) async {
    final message = _messages[_read(row)?.key];
    if (message == null) return false;
    if (message.spoken != null) return true;
    message.spoken = spoken;
    _touch();
    await _save();
    unawaited(_finishVoice(message));
    return true;
  }

  Future<void> _finishVoice(ChatMessage message) async {
    final rules = _rules.current;
    final rule = rules.find(message.chat);
    if (rule == null) return;
    await _shorten(message, rule);
    final shown = message.notice;
    if (shown != null ||
        (rule.alert == Alert.mention && rules.mentionsMe(message.spoken!))) {
      message.notice = await _notify(
        _noticeTitle(rule, message),
        _cut('🎤 ${message.brief}'),
        replaces: shown,
      );
    }
  }

  /// Fasst eine lange Sprachnachricht zusammen. Meldung und Tab warten auf
  /// dieselbe Antwort.
  Future<void> _shorten(ChatMessage message, ChatRule rule) =>
      _shortening[message.key] ??= _askShort(message, rule).whenComplete(() {
        // Ohne Klammern käme das Future selbst zurück und wartete auf sich.
        _shortening.remove(message.key);
      });

  Future<void> _askShort(ChatMessage message, ChatRule rule) async {
    final from = rule.voice;
    final spoken = message.spoken;
    if (from == null || spoken == null || message.short != null) return;
    // Ohne Länge zählt der Text, etwa zwei Wörter pro Sekunde.
    final length =
        message.length ?? Duration(seconds: spoken.split(' ').length ~/ 2);
    if (length < from) return;
    final short = await _ask(voiceInstructions, spoken);
    if (short == null) return;
    message.short = short;
    _touch();
    await _save();
  }

  /// Der Stand für den Desktop, sobald er neuer als [known] ist.
  Future<Map<String, Object?>> pull(int? known) async {
    final end = DateTime.now().add(wait);
    while (true) {
      _checkRules();
      final left = end.difference(DateTime.now());
      if (_revision != known || left <= Duration.zero) break;
      const tick = Duration(seconds: 2);
      await _changed.future.timeout(
        left < tick ? left : tick,
        onTimeout: () {},
      );
    }
    if (_revision == known) return {'revision': _revision};
    final rules = _rules.current;
    for (final rule in rules.rules) {
      unawaited(_refresh(rule));
    }
    return {
      'revision': _revision,
      'problems': rules.problems,
      'chats': [for (final rule in rules.rules) _toJson(rule)],
    };
  }

  Map<String, Object?> _toJson(ChatRule rule) {
    final messages = _of(rule);
    return {
      'title': rule.title,
      'chat': messages.lastOrNull?.chat ?? rule.chat,
      'group': messages.lastOrNull?.isGroup ?? false,
      'summary': _summaries[rule.title]?.text,
      'busy': _summarizing.contains(rule.title),
      'messages': [
        for (final m in messages) {...m.toJson(), 'voice': m.isVoice},
      ],
    };
  }

  /// Eine Änderung an `chats.md` gilt sofort.
  void _checkRules() {
    final rules = _rules.current;
    final now = [
      for (final r in rules.rules)
        [r.title, r.chat, r.important, r.keep, r.voice].join('|'),
      ...rules.problems,
    ].join('\n');
    if (now == _seenRules) return;
    _seenRules = now;
    _summaries.clear();
    _touch();
  }

  /// Was seit gestern um diese Zeit kam, neu zusammengefasst, wenn sich etwas
  /// geändert hat.
  Future<void> _refresh(ChatRule rule) async {
    final since = _now().subtract(_window);
    final messages = [
      for (final m in _of(rule))
        if (m.time.isAfter(since)) m,
    ];
    if (messages.isEmpty) {
      if (_summaries.remove(rule.title) != null) _touch();
      return;
    }
    if (_summaries[rule.title]?.of == _stateOf(messages)) return;
    if (!_summarizing.add(rule.title)) return;
    try {
      for (final message in messages) {
        await _shorten(message, rule);
      }
      final of = _stateOf(messages);
      final text = await _summarize(rule, messages);
      // Ohne Modell nicht dauernd neu versuchen, erst bei der nächsten.
      _summaries[rule.title] = _Summary(of, text ?? '');
    } finally {
      _summarizing.remove(rule.title);
      _touch();
    }
  }

  static String _stateOf(List<ChatMessage> messages) =>
      '${messages.first.key} ${messages.length} ${messages.last.key} '
      '${messages.where((m) => m.spoken != null).length}';

  Future<String?> _summarize(ChatRule rule, List<ChatMessage> messages) {
    final important = rule.important.isEmpty
        ? ''
        : '\nBesonders wichtig ist ihm: ${rule.important}';
    final lines = [
      for (final m in messages)
        '${_clock(m.time)}, ${m.sender}: '
            '${(m.spoken ?? m.text).replaceAll(RegExp(r'\s+'), ' ')}',
    ].join('\n');
    return _ask(
      '$chatInstructions${ownerHint(_rules.current.names)}$important',
      // Bei sehr vielen zählen die neuesten.
      lines.length <= _maxPrompt
          ? lines
          : lines.substring(lines.length - _maxPrompt),
    );
  }

  /// `null`, wenn das Modell nicht läuft. Eine Frage nach der anderen, sonst
  /// bremsen sie sich gegenseitig aus.
  Future<String?> _ask(String instructions, String text) {
    final llm = _llm;
    if (llm == null) return Future.value();
    final answer = _model.then<String?>((_) async {
      try {
        final result = await llm(instructions, text);
        return result.isEmpty ? null : result;
      } on LlmUnavailable catch (e) {
        stderr.writeln(e);
        return null;
      }
    });
    _model = answer.then((_) {}, onError: (_) {});
    return answer;
  }

  /// Räumt auf und meldet fällige Zusammenfassungen.
  Future<void> tick() async {
    final rules = _rules.current;
    final before = _messages.length;
    _messages.removeWhere((_, m) => _isOld(m, rules.find(m.chat)));
    if (_messages.length != before) {
      _touch();
      await _save();
    }
    for (final rule in rules.rules) {
      final digest = rule.digest;
      if (digest == null) continue;
      final now = _now();
      var due = DateTime(now.year, now.month, now.day, 0, digest);
      // War der Laptop aus, kommt sie beim nächsten Start.
      if (due.isAfter(now)) {
        due = DateTime(now.year, now.month, now.day - 1, 0, digest);
      }
      final last = _digests[rule.title];
      if (last != null && !last.isBefore(due)) continue;
      _digests[rule.title] = now;
      await _save();
      // Beim ersten Mal nicht gleich melden, erst zur nächsten Uhrzeit.
      if (last == null) continue;
      final messages = [
        for (final m in _of(rule))
          if (!m.inDigest) m,
      ];
      if (messages.isEmpty) continue;
      for (final message in messages) {
        message.inDigest = true;
      }
      await _save();
      final count = messages.length == 1
          ? 'eine neue Nachricht'
          : '${messages.length} neue Nachrichten';
      await _notify(
        '${rule.title}: $count',
        _cut(
          await _summarize(rule, messages) ??
              messages.reversed
                  .take(3)
                  .map((m) => '${m.sender}: ${m.brief}')
                  .join('\n'),
        ),
      );
    }
  }

  Future<void> _alert(
    ChatRules rules,
    ChatRule rule,
    List<ChatMessage> messages,
  ) async {
    final wanted = switch (rule.alert) {
      Alert.always => messages,
      Alert.mention => [
        for (final m in messages)
          if (rules.mentionsMe(m.text)) m,
      ],
      Alert.never => const <ChatMessage>[],
    };
    if (wanted.isEmpty) return;
    if (wanted.length > 2) {
      // Nach einer Pause nicht alles einzeln.
      await _notify(
        '${rule.title}: ${wanted.length} neue Nachrichten',
        _cut('${wanted.last.sender}: ${wanted.last.brief}'),
      );
      return;
    }
    for (final message in wanted) {
      message.notice = await _notify(
        _noticeTitle(rule, message),
        _cut(message.brief),
      );
    }
  }

  static String _noticeTitle(ChatRule rule, ChatMessage message) =>
      message.isGroup ? '${rule.title}: ${message.sender}' : rule.title;

  static String _cut(String text) =>
      text.length <= _maxNotice ? text : '${text.substring(0, _maxNotice)} …';

  List<ChatMessage> _of(ChatRule rule) => [
    for (final m in _messages.values)
      if (rule.matches(m.chat)) m,
  ]..sort((a, b) => a.time.compareTo(b.time));

  /// Ohne Regel, etwa nach einem Tippfehler in der Datei, bleibt sie noch 90
  /// Tage liegen.
  bool _isOld(ChatMessage message, ChatRule? rule) => message.time.isBefore(
    _now().subtract(rule?.keep ?? const Duration(days: 90)),
  );

  static final _group = RegExp(r'^(.*) \(Gruppe (.+)\)$', dotAll: true);

  /// `null`, wenn es keine WhatsApp ist.
  static ChatMessage? _read(Map<String, Object?> row) {
    final {'app': app, 'sender': name, 'text': text, 'time': time} = {
      'app': row['app'],
      'sender': row['sender'],
      'text': row['text'],
      'time': row['time'],
    };
    if (app != 'com.whatsapp' ||
        name is! String ||
        text is! String ||
        time is! int) {
      return null;
    }
    final group = _group.firstMatch(name);
    return ChatMessage(
      chat: group?[2] ?? name,
      isGroup: group != null,
      sender: group?[1] ?? name,
      text: text,
      time: DateTime.fromMillisecondsSinceEpoch(time),
    );
  }

  static String _clock(DateTime time) =>
      '${time.day}.${time.month}. ${'${time.hour}'.padLeft(2, '0')}:'
      '${'${time.minute}'.padLeft(2, '0')}';

  void _touch() {
    _revision++;
    final changed = _changed;
    _changed = Completer();
    changed.complete();
  }

  /// Erst daneben, dann tauschen, damit ein Absturz nichts zerstört.
  Future<void> _save() => _saving = _saving.then((_) async {
    final next = File('${_file.path}.neu');
    await next.writeAsString(
      jsonEncode({
        'messages': [..._messages.values],
        'digests': {
          for (final MapEntry(:key, :value) in _digests.entries)
            key: value.toIso8601String(),
        },
      }),
      flush: true,
    );
    await next.rename(_file.path);
  });
}

/// Über `notify-send`. Fehlt es, bleibt es beim Tab.
Future<int?> notifyDesktop(String title, String text, {int? replaces}) async {
  try {
    final result = await Process.run('notify-send', [
      '--app-name=miniclaw',
      '--print-id',
      if (replaces != null) '--replace-id=$replaces',
      '--',
      title,
      // Sonst würde "<b>" in einer Nachricht die Schrift ändern.
      const HtmlEscape(HtmlEscapeMode.element).convert(text),
    ]).timeout(const Duration(seconds: 5));
    return int.tryParse('${result.stdout}'.trim());
  } on Exception catch (e) {
    stderr.writeln('Meldung: $e');
    return null;
  }
}
