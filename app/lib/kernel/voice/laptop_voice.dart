import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'voice.dart';

/// Spricht mit dem Voice-Server am Laptop.
class LaptopVoice implements SpeechToText, TextToSpeech, QuestionAnswering {
  LaptopVoice({required this.url, required this.token}) {
    checkUrl(url);
  }

  final Uri url;
  final String token;
  final _client = HttpClient()..connectionTimeout = const Duration(seconds: 5);

  /// Das Token darf nur verschlüsselt über die Leitung, außer am Gerät selbst.
  static void checkUrl(Uri url) {
    final local = url.host == 'localhost' || url.host == '127.0.0.1';
    if (url.host.isEmpty || !(url.isScheme('https') || local)) {
      throw const VoiceException('Die Adresse muss mit https:// beginnen');
    }
  }

  Future<void> check() => _send('GET', 'health', const Duration(seconds: 8));

  @override
  Future<String> transcribe(Uint8List audio) async {
    final body = await _send(
      'POST',
      'stt',
      const Duration(seconds: 70),
      body: audio,
      // Der Server erkennt WAV und Ogg am Inhalt.
      type: ContentType.binary,
    );
    final json = jsonDecode(utf8.decode(body)) as Map<String, Object?>;
    return json['text']! as String;
  }

  @override
  Future<Uint8List> synthesize(String text) => _send(
    'POST',
    'tts',
    const Duration(seconds: 70),
    body: utf8.encode(jsonEncode({'text': text})),
    type: ContentType.json,
  );

  @override
  Future<String> ask(String question, {required String context}) async =>
      (await _askModel('ask', {'text': question, 'context': context}))['text']!
          as String;

  @override
  Future<String> summarize(String messages) async =>
      (await _askModel('summary', {'text': messages}))['text']! as String;

  @override
  Future<List<String>> findTasks(String messages) async =>
      ((await _askModel('tasks', {'text': messages}))['tasks']! as List).cast();

  Future<Map<String, Object?>> _askModel(
    String path,
    Map<String, String> request,
  ) async {
    // Nach einer Pause lädt der Laptop zuerst das Modell.
    final body = await _send(
      'POST',
      path,
      const Duration(seconds: 110),
      body: utf8.encode(jsonEncode(request)),
      type: ContentType.json,
    );
    return jsonDecode(utf8.decode(body)) as Map<String, Object?>;
  }

  /// Für Module, die am Laptop mehr brauchen als Sprache.
  Future<Map<String, Object?>> send(
    String method,
    String path, [
    Map<String, Object?>? body,
    Duration timeout = const Duration(seconds: 20),
  ]) async {
    final answer = await _send(
      method,
      path,
      timeout,
      body: body == null ? null : utf8.encode(jsonEncode(body)),
      type: ContentType.json,
    );
    return jsonDecode(utf8.decode(answer)) as Map<String, Object?>;
  }

  /// Anfrage an den Briefkasten zwischen Desktop und Handy. Er antwortet erst,
  /// wenn es etwas Neues gibt, spätestens nach 25 Sekunden.
  Future<Map<String, Object?>> remote(String path, Map<String, Object?> body) =>
      send('POST', 'remote/$path', body, const Duration(seconds: 40));

  void close() => _client.close(force: true);

  Future<Uint8List> _send(
    String method,
    String path,
    Duration timeout, {
    List<int>? body,
    ContentType? type,
  }) async {
    try {
      return await _exchange(method, path, body, type).timeout(timeout);
    } on TimeoutException {
      throw const VoiceException('Voice-Server antwortet nicht');
    } on IOException {
      throw const VoiceException('Voice-Server nicht erreichbar');
    }
  }

  Future<Uint8List> _exchange(
    String method,
    String path,
    List<int>? body,
    ContentType? type,
  ) async {
    final base = url.path.endsWith('/') ? url.path : '${url.path}/';
    final request = await _client.openUrl(
      method,
      url.replace(path: '$base$path'),
    );
    // Sonst ginge das Token an ein fremdes Ziel mit.
    request.followRedirects = false;
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    if (body != null) {
      request.headers.contentType = type;
      request.contentLength = body.length;
      request.add(body);
    }
    final response = await request.close();
    final bytes = BytesBuilder(copy: false);
    await response.forEach(bytes.add);
    if (response.statusCode == HttpStatus.unauthorized) {
      throw const VoiceException('Token stimmt nicht');
    }
    if (response.statusCode == HttpStatus.serviceUnavailable) {
      throw const VoiceException('Die KI am Laptop läuft nicht');
    }
    if (response.statusCode != HttpStatus.ok) {
      throw VoiceException('Voice-Server meldet ${response.statusCode}');
    }
    return bytes.takeBytes();
  }
}
