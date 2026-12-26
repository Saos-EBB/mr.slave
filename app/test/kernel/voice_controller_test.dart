import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miniclaw/kernel/actions.dart';
import 'package:miniclaw/kernel/database.dart';
import 'package:miniclaw/kernel/plugin/plugin.dart';
import 'package:miniclaw/kernel/plugin/plugin_host.dart';
import 'package:miniclaw/kernel/voice/audio.dart';
import 'package:miniclaw/kernel/voice/voice_commands.dart';
import 'package:miniclaw/kernel/voice/voice_controller.dart';
import 'package:miniclaw/plugins/glossary/glossary.dart';
import 'package:miniclaw/plugins/glossary/glossary_plugin.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FakeAudio extends Audio {
  var played = 0;

  @override
  Future<void> startRecording() async {}
  @override
  Future<Uint8List> stopRecording() async => Uint8List(50);
  @override
  Future<void> stop() async {}
  @override
  Future<void> play(Uint8List wav) async => played++;
}

class _Reader extends MiniclawPlugin {
  @override
  String get id => 'reader';
  @override
  String get name => 'Vorleser';
  @override
  List<VoicePattern> get voicePatterns => [
    for (final (word, aloud) in const [('lies', true), ('tu was', false)])
      VoicePattern(
        RegExp('^$word\$', caseSensitive: false),
        (_, _) async => (message: 'Text', undo: null, details: null),
        aloud: aloud,
      ),
  ];
}

void main() {
  sqfliteFfiInit();

  test('Stimme aus: nur Vorlesen auf Zuruf spricht noch', () async {
    FlutterSecureStorage.setMockInitialValues({});
    var heard = '';
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      await request.drain<void>();
      request.response.add(utf8.encode(jsonEncode({'text': heard})));
      await request.response.close();
    });
    final db = await openKernelDatabase(
      databaseFactoryFfi,
      inMemoryDatabasePath,
    );
    addTearDown(db.close);
    final actions = EntryActions(db);
    final plugins = await PluginHost.start(db, actions, [
      _Reader(),
      GlossaryPlugin(
        Glossary(const [(heard: 'Lias', meant: 'Lies', whole: false)]),
      ),
    ]);
    final audio = _FakeAudio();
    final voice = VoiceController(
      VoiceCommands(actions, plugins),
      audio: audio,
    );
    await voice.configure('http://127.0.0.1:${server.port}', 't');

    Future<int> playedAfter(String text) async {
      heard = text;
      audio.played = 0;
      await voice.startRecording();
      await voice.finishRecording();
      return audio.played;
    }

    expect(await playedAfter('Tu was.'), 1);
    expect(await playedAfter('Mach die Stimme aus.'), 0);
    expect(await playedAfter('Tu was.'), 0);
    expect(await playedAfter('Lies.'), 1);

    // Das Glossar bessert vor dem Verstehen aus, gemeldet wird das Gehörte.
    String? reported;
    voice.onOutcome = (outcome, heard) => reported = heard;
    expect(await playedAfter('Lias.'), 1);
    expect(reported, 'Lias');

    // Bleibt nach einem Neustart aus.
    final restarted = VoiceController(VoiceCommands(actions, plugins));
    await restarted.load();
    expect(restarted.speaksReplies, isFalse);

    expect(await playedAfter('Stimme an'), 1);
    expect(voice.speaksReplies, isTrue);
  });
}
