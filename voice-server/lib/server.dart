import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'chats.dart';
import 'engines.dart';
import 'jobs.dart';
import 'llm.dart';
import 'remote.dart';

/// Nimmt nur Anfragen mit gültigem Bearer-Token an, bindet nur an localhost.
class VoiceServer {
  VoiceServer({
    required this.token,
    required this.stt,
    required this.tts,
    this.llm,
    this.jobs,
    this.chats,
    Remote? remote,
  }) : remote = remote ?? Remote() {
    if (token.isEmpty) throw ArgumentError('Token darf nicht leer sein');
  }

  final String token;
  final Stt stt;
  final Tts tts;
  final Llm? llm;

  /// `null`: Aufträge an Claude und feste Befehle sind aus.
  final Jobs? jobs;

  /// `null`: Der Tab "Chats" ist aus.
  final Chats? chats;

  /// Befehle vom Desktop ans Handy.
  final Remote remote;

  /// Gut fünf Minuten WAV mit 16 kHz mono.
  static const _maxAudio = 10 * 1024 * 1024;
  static const _maxText = 16 * 1024;

  /// Alle Einträge samt Verlauf.
  static const _maxState = 32 * 1024 * 1024;

  Future<HttpServer> start(int port) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    server.listen(_handle);
    return server;
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    try {
      await _route(request);
    } on _HttpError catch (e) {
      response.statusCode = e.status;
      _json(response, {'error': e.message});
    } catch (e, stack) {
      stderr.writeln('${request.method} ${request.uri.path}: $e\n$stack');
      response.statusCode = HttpStatus.internalServerError;
      _json(response, {'error': 'Interner Fehler, siehe Server-Log'});
    } finally {
      await response.close();
    }
  }

  Future<void> _route(HttpRequest request) async {
    final auth = request.headers.value(HttpHeaders.authorizationHeader);
    if (auth != 'Bearer $token') {
      throw const _HttpError(HttpStatus.unauthorized, 'Token falsch');
    }
    switch ((request.method, request.uri.path)) {
      case ('GET', '/health'):
        _json(request.response, {'ok': true});
      case ('POST', '/stt'):
        final audio = await _body(request, _maxAudio);
        if (!_isWav(audio) && !_isOgg(audio)) {
          throw const _HttpError(
            HttpStatus.badRequest,
            'WAV oder Ogg erwartet',
          );
        }
        final wav = _isOgg(audio) ? await oggToWav(audio) : audio;
        _json(request.response, {'text': await stt(wav)});
      case ('POST', '/tts'):
        final audio = await tts(_text(_object(await _body(request, _maxText))));
        request.response.headers.contentType = ContentType('audio', 'wav');
        request.response.add(audio);
      case ('POST', '/ask'):
        final body = _object(await _body(request, _maxText));
        final context = body['context'];
        _json(request.response, {
          'text': await _llm(
            '$askInstructions\n\n${context is String ? context : ''}',
            _text(body),
          ),
        });
      case ('POST', '/summary'):
        final text = _text(_object(await _body(request, _maxText)));
        final summary = await _llm(summaryInstructions, text);
        _json(request.response, {'text': dropUnknownSenders(summary, text)});
      case ('POST', '/tasks'):
        final text = _text(_object(await _body(request, _maxText)));
        final answer = await _llm(taskInstructions, text);
        _json(request.response, {'tasks': parseTasks(answer, text)});
      default:
        if (request.uri.pathSegments case ['remote', final action]) {
          return _routeRemote(request, action);
        }
        if (request.uri.pathSegments case ['chats', final action]) {
          return _routeChats(request, action);
        }
        await _routeJobs(request);
    }
  }

  Future<void> _routeRemote(HttpRequest request, String action) async {
    if (request.method != 'POST') {
      throw const _HttpError(HttpStatus.notFound, 'Gibt es nicht');
    }
    final body = _object(await _body(request, _maxState));
    String text(String key) => switch (body[key]) {
      final String value when value.isNotEmpty => value,
      _ => throw _HttpError(HttpStatus.badRequest, '$key fehlt'),
    };
    const gone = {'status': 'gone'};
    final answer = switch (action) {
      'send' => remote.send(
        text('id'),
        text('op'),
        body['args'],
        switch (body['ttl']) {
          final int seconds => Duration(seconds: seconds),
          _ => null,
        },
      ).toJson(),
      'result' =>
        (await remote.result(text('id'), body['known'] as String?))?.toJson() ??
            gone,
      'cancel' => remote.cancel(text('id'))?.toJson() ?? gone,
      'next' => await _nextCommand(body['active']),
      'update' => {
        'ok': remote.update(
          text('id'),
          RemoteStatus.values.asNameMap()[text('status')] ??
              (throw const _HttpError(HttpStatus.badRequest, 'status falsch')),
          result: body['result'],
          error: body['error'] as String?,
        ),
      },
      'push' => _pushState(body['state']),
      'pull' => await remote.pull(body['revision'] as int?),
      _ => throw const _HttpError(HttpStatus.notFound, 'Gibt es nicht'),
    };
    _json(request.response, answer);
  }

  Future<void> _routeChats(HttpRequest request, String action) async {
    const missing = _HttpError(HttpStatus.notFound, 'Gibt es nicht');
    final chats = this.chats;
    if (request.method != 'POST' || chats == null) throw missing;
    final body = _object(await _body(request, _maxState));
    _json(request.response, switch ((action, body)) {
      ('push', {'messages': final List<Object?> rows}) => {
        'voices': await chats.push(rows),
      },
      (
        'voice',
        {'message': final Map<String, Object?> row, 'text': final String text},
      ) =>
        {'ok': await chats.addVoice(row, text)},
      ('pull', _) => await chats.pull(body['revision'] as int?),
      ('push' || 'voice', _) => throw const _HttpError(
        HttpStatus.badRequest,
        'Unvollständig',
      ),
      _ => throw missing,
    });
  }

  Future<Map<String, Object?>> _nextCommand(Object? active) async {
    final command = await remote.next({
      if (active is List) ...active.whereType<String>(),
    });
    return {
      'hasState': remote.hasState,
      if (command != null)
        'command': {'id': command.id, 'op': command.op, 'args': command.args},
    };
  }

  Map<String, Object?> _pushState(Object? state) {
    if (state is! Map) {
      throw const _HttpError(HttpStatus.badRequest, 'state fehlt');
    }
    remote.push(state);
    return {'ok': true};
  }

  Future<void> _routeJobs(HttpRequest request) async {
    final response = request.response;
    const missing = _HttpError(HttpStatus.notFound, 'Gibt es nicht');
    final jobs = this.jobs;
    if (jobs == null) throw missing;
    Job job(String id) => jobs.find(id) ?? (throw missing);
    switch ((request.method, request.uri.pathSegments)) {
      case ('GET', ['projects']):
        _json(response, {'projects': await jobs.projects()});
      case ('GET', ['commands']):
        _json(response, {'commands': jobs.commands});
      case ('POST', ['commands']):
        final name = _text(_object(await _body(request, _maxText)));
        final added = await jobs.addCommand(name);
        if (added == null) throw missing;
        _json(response, added.toJson());
      case ('GET', ['jobs']):
        _json(response, {'jobs': jobs.all});
      case ('POST', ['jobs']):
        final body = _object(await _body(request, _maxText));
        final project = body['project'];
        if (project is! String) {
          throw const _HttpError(HttpStatus.badRequest, 'project fehlt');
        }
        final added = await jobs.add(project, _text(body));
        if (added == null) throw missing;
        _json(response, added.toJson());
      case ('GET', ['jobs', final id]):
        _json(response, job(id).toJson());
      case ('POST', ['jobs', final id, 'stop']):
        await jobs.stop(job(id));
        _json(response, job(id).toJson());
      default:
        throw missing;
    }
  }

  Future<String> _llm(String instructions, String text) async {
    const unavailable = _HttpError(
      HttpStatus.serviceUnavailable,
      'Sprachmodell läuft nicht',
    );
    final llm = this.llm;
    if (llm == null) throw unavailable;
    try {
      return await llm(instructions, text);
    } on LlmUnavailable catch (e) {
      stderr.writeln(e);
      throw unavailable;
    }
  }

  static Future<Uint8List> _body(HttpRequest request, int max) async {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in request) {
      bytes.add(chunk);
      if (bytes.length > max) {
        throw const _HttpError(HttpStatus.requestEntityTooLarge, 'Zu groß');
      }
    }
    return bytes.takeBytes();
  }

  static bool _isOgg(Uint8List b) =>
      b.length > 44 &&
      ascii.decode(b.sublist(0, 4), allowInvalid: true) == 'OggS';

  static bool _isWav(Uint8List b) =>
      b.length > 44 &&
      ascii.decode(b.sublist(0, 4), allowInvalid: true) == 'RIFF' &&
      ascii.decode(b.sublist(8, 12), allowInvalid: true) == 'WAVE';

  static Map<String, Object?> _object(Uint8List body) {
    try {
      if (jsonDecode(utf8.decode(body)) case final Map<String, Object?> json) {
        return json;
      }
    } on FormatException {
      // Gleiche Antwort wie bei fehlendem Text.
    }
    return const {};
  }

  static String _text(Map<String, Object?> body) {
    if (body['text'] case final String text when text.trim().isNotEmpty) {
      return text;
    }
    throw const _HttpError(HttpStatus.badRequest, '{"text": "..."} erwartet');
  }

  static void _json(HttpResponse response, Map<String, Object?> body) {
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(body));
  }
}

class _HttpError implements Exception {
  const _HttpError(this.status, this.message);
  final int status;
  final String message;
}
