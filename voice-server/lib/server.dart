import 'dart:io';

/// Nimmt nur Anfragen mit gültigem Bearer-Token an, bindet nur an localhost.
class VoiceServer {
  VoiceServer({required this.token}) {
    if (token.isEmpty) throw ArgumentError('Token darf nicht leer sein');
  }

  final String token;

  Future<HttpServer> start(int port) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    server.listen(_handle);
    return server;
  }

  Future<void> _handle(HttpRequest request) async {
    final auth = request.headers.value(HttpHeaders.authorizationHeader);
    request.response.statusCode = auth == 'Bearer $token'
        ? HttpStatus.notFound
        : HttpStatus.unauthorized;
    await request.response.close();
  }
}
