import 'dart:convert';
import 'dart:io';

/// Beantwortet [question]. [context] sind Datum und Termine vom Handy.
typedef Llm = Future<String> Function(String question, String context);

class LlmUnavailable implements Exception {
  const LlmUnavailable(this.reason);
  final Object reason;

  @override
  String toString() => 'LLM nicht erreichbar: $reason';
}

const _instructions =
    'Du bist der Sprachassistent von miniclaw. Du antwortest '
    'immer auf Deutsch. Deine Antwort wird vorgelesen: '
    'höchstens drei kurze Sätze, einfaches Deutsch, keine Listen, kein '
    'Markdown, keine Emojis.\n'
    'Wissensfragen beantwortest du direkt aus deinem Wissen, zum Beispiel '
    'Zahlen, Orte, Geschichte und Erklärungen.\n'
    'Du hast kein Internet. Nur bei Wetter, Nachrichten, Preisen und anderem, '
    'was sich täglich ändert, sagst du, dass du es nicht wissen kannst.\n'
    'Fragen zu Terminen beantwortest du nur aus dem Kalender unten. Uhrzeiten '
    'nennst du genau so, wie sie dort stehen, zum Beispiel "14:30 Uhr".\n'
    'Du kannst nichts eintragen, ändern oder starten.';

/// llama-server auf diesem Rechner. Andere Adressen sind nicht erlaubt, weil
/// Fragen und Termine den Laptop nicht verlassen sollen.
Llm localLlm(Uri url, {Duration timeout = const Duration(seconds: 100)}) {
  if (!url.isScheme('http') || !{'127.0.0.1', 'localhost'}.contains(url.host)) {
    throw FormatException('LLM_URL muss auf 127.0.0.1 zeigen', '$url');
  }
  final client = HttpClient();
  Future<String> ask(String question, String context) async {
    final request = await client.postUrl(url.resolve('/v1/chat/completions'));
    request.headers.contentType = ContentType.json;
    request.add(
      utf8.encode(
        jsonEncode({
          'messages': [
            {'role': 'system', 'content': '$_instructions\n\n$context'},
            {'role': 'user', 'content': question},
          ],
          'max_tokens': 300,
          'temperature': 0.3,
          'chat_template_kwargs': {'enable_thinking': false},
        }),
      ),
    );
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('Status ${response.statusCode}');
    }
    final json = jsonDecode(body);
    final text = json['choices'][0]['message']['content'] as String;
    return text.replaceAll(RegExp(r'[*#`]'), '').trim();
  }

  return (question, context) async {
    try {
      return await ask(question, context).timeout(timeout);
    } on Exception catch (e) {
      throw LlmUnavailable(e);
    }
  };
}
