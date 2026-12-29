import '../../kernel/day.dart';
import '../../kernel/plugin/plugin.dart';
import '../../kernel/voice/speech.dart';
import '../../kernel/voice/synonyms.dart';
import '../../kernel/voice/voice.dart';
import 'report_page.dart';

typedef ReportSource = Future<List<ReportPart>> Function(QuestionAnswering? ai);

/// "Bericht": was ansteht, dazu was die anderen Module beitragen.
class ReportPlugin extends MiniclawPlugin {
  ReportPlugin({required this.others, this.today = Day.today});

  /// Die Teile der aktiven Module.
  final ReportSource others;
  final Day Function() today;

  @override
  String get id => 'report';

  @override
  String get name => 'Bericht';

  @override
  List<SpokenAction> get spokenActions => const [
    SpokenAction(
      id: 'report.all',
      label: 'Bericht',
      command: 'bericht',
      synonyms: [
        'einen bericht machen',
        'einen bericht geben',
        'den bericht vorlesen',
        'was ist los',
        'was ist alles los',
        'was ist bei mir los',
        'was ist so los',
        'was geht ab',
        'what to do',
        'was ist zu tun',
        'was muss ich tun',
        'was muss ich machen',
        'was hab ich zu tun',
        'bring mich auf den neuesten stand',
        'bring mich auf den stand',
      ],
    ),
  ];

  @override
  List<VoicePattern> get voicePatterns => [
    VoicePattern(
      RegExp(
        r'^(?:(?:mach|gib|erstell|sag|zeig|lies)e?(?: mir)?(?: bitte| mal)*'
        r'(?: einen?| den| meinen| ein)? )?(?:kurzen )?'
        r'(?:tages|lage)?(?:bericht|briefing|update)'
        r'(?:,? was\b.*| (?:über|von|für) (?:heute|alles|allem|den tag)| vor)?$',
        caseSensitive: false,
      ),
      (_, context) => _report(context),
      aloud: true,
    ),
  ];

  Future<VoiceReply> _report(PluginContext context) async {
    final day = today();
    final tomorrow = [
      for (final o in await context.entries.on(day.addDays(1)))
        if (!o.done) entryText(o.entry),
    ];
    final parts = <ReportPart>[
      (
        title: 'Termine und Aufgaben',
        lines: [
          todayText(await context.entries.on(day)),
          if (tomorrow.isNotEmpty) 'Morgen: ${tomorrow.join('. ')}.',
        ],
        details: null,
      ),
      ...await others(context.ai),
    ];
    return VoiceReply(
      [for (final part in parts) _spoken(part)].join(' '),
      page: ReportPage(parts: parts),
    );
  }

  static String _spoken(ReportPart part) => [
    '${part.title}.',
    for (final line in part.lines)
      RegExp(r'[.!?]$').hasMatch(line) ? line : '$line.',
  ].join(' ');
}
