import '../../kernel/device/phone.dart';
import '../../kernel/device/phone_command.dart';
import '../../kernel/plugin/plugin.dart';
import '../../kernel/voice/synonyms.dart';
import 'music_actions.dart';

/// Musik läuft immer über SAOS YT.
class MusicPlugin extends MiniclawPlugin {
  MusicPlugin({this.phone = const Phone()});

  final Phone phone;

  static const _saosYt = 'dev.saos.yt';

  @override
  String get id => 'music';

  @override
  String get name => 'Musik';

  @override
  List<SpokenAction> get spokenActions => musicActions;

  @override
  List<VoicePattern> get voicePatterns => [
    for (final (pattern, key, message) in const [
      (
        r'(?:(?:musik|lied)[- ]?)?(?:pause|stopp?)|(?:pausiere?|stoppe?) (?:die )?'
            r'musik|(?:mach )?(?:die )?musik (?:aus|anhalten)',
        MediaKey.pause,
        'Musik ist aus',
      ),
      (
        r'(?:musik[- ]?)?weiter(?:spielen)?|spiele? weiter',
        MediaKey.play,
        'Musik läuft weiter',
      ),
      (
        r'(?:spiele? )?(?:das )?nächste[sr]? (?:lied|song|musik)',
        MediaKey.next,
        'Nächstes Lied',
      ),
      (
        r'(?:spiele? )?(?:das )?(?:vorige|letzte)[sr]? (?:lied|song|musik)',
        MediaKey.previous,
        'Voriges Lied',
      ),
    ])
      phoneCommand('^(?:$pattern)\$', (_) async {
        await phone.pressMediaKey(key);
        return message;
      }),
    phoneCommand(
      r'^(?:(?:spiele?|mach)[- ]?(?:mir )?(?:bitte )?(?:die |etwas )?)?'
      r'musik(?: (?:an|ab))?$',
      (_) => _openMusic(),
    ),
    phoneCommand(
      r'^spiele? (?:mir )?(?:bitte )?(?:(?:das |den )?(?:lied|song|titel) )?'
      r'(.+?)(?: ab)?$',
      // "Spiel mit dem Kleinen morgen um 10".
      _playTitle,
      unlessEntry: true,
    ),
    phoneCommand(
      r'^(?:öffne|geh auf) (?:https?://)?(?:www\.|m\.|music\.)?youtube\.com$',
      (_) => _openMusic(),
    ),
    // Whisper schreibt den Namen nach Gehör.
    phoneCommand(
      r'^(?:öffne|starte) (?:die )?(?:saos|saus|sauce|chaos|youtube|yt)'
      r'(?:[- ](?:yt|youtube|app))*$',
      (_) => _openMusic(),
    ),
  ];

  Future<String> _openMusic() async {
    await phone.openApp(_saosYt);
    return 'SAOS YT ist offen';
  }

  Future<String?> _playTitle(RegExpMatch m) async {
    await phone.playSearch(_saosYt, m[1]!);
    return 'Spiele ${m[1]}';
  }
}
