import 'dart:io';

import 'audio.dart';

/// Mikrofon und Lautsprecher am Laptop.
class DesktopAudio extends Audio {
  @override
  Future<bool> hasHeadphones() async {
    try {
      final info = await Process.run('pactl', ['get-default-sink']);
      final sink = '${info.stdout}'.trim();
      // Wie am Handy zählt Bluetooth immer als Kopfhörer.
      if (sink.startsWith('bluez')) return true;
      final all = await Process.run(
        'pactl',
        ['list', 'sinks'],
        environment: {'LC_ALL': 'C'},
      );
      final own = '${all.stdout}'
          .split(RegExp(r'^Sink #', multiLine: true))
          .where((block) => block.contains('Name: $sink\n'));
      return own.any(
        (block) => RegExp(
          'Active Port: .*(?:headphone|headset)',
          caseSensitive: false,
        ).hasMatch(block),
      );
    } on ProcessException {
      return false;
    }
  }

  @override
  void onUnplugged(void Function() stop) {}
}
