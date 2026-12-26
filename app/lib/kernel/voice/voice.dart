import 'dart:typed_data';

abstract interface class SpeechToText {
  /// [audio]: WAV mit 16 kHz, mono, 16 Bit, oder Ogg Opus.
  Future<String> transcribe(Uint8List audio);
}

abstract interface class TextToSpeech {
  Future<Uint8List> synthesize(String text);
}

abstract interface class QuestionAnswering {
  /// [context]: was die Antwort wissen soll, etwa Datum und Termine.
  Future<String> ask(String question, {required String context});

  /// [messages]: neue Chats und Mails, eine pro Zeile.
  Future<String> summarize(String messages);

  /// Was laut [messages] zu tun ist, als "Absender: Aufgabe".
  Future<List<String>> findTasks(String messages);
}

/// Meldung ist für die Anzeige gedacht.
class VoiceException implements Exception {
  const VoiceException(this.message);
  final String message;
}
