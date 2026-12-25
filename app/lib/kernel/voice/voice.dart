import 'dart:typed_data';

abstract interface class SpeechToText {
  /// [wav]: 16 kHz, mono, 16 Bit.
  Future<String> transcribe(Uint8List wav);
}

abstract interface class TextToSpeech {
  Future<Uint8List> synthesize(String text);
}

/// Meldung ist für die Anzeige gedacht.
class VoiceException implements Exception {
  const VoiceException(this.message);
  final String message;
}
