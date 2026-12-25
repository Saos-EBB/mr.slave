import 'package:flutter/services.dart';

const _channel = MethodChannel('miniclaw/talk');

/// `true`, wenn die Bixby-Taste die App gerade nach vorne geholt hat. Jeder
/// Druck zählt nur einmal.
Future<bool> takeTalkKey() async =>
    await _channel.invokeMethod<bool>('take') ?? false;
