import 'dart:math';

/// Das Projekt, das in [text] vorkommt, auch leicht verhört: "Sausgone" ist
/// saosgone. `null`, wenn keins passt.
String? projectIn(String text, List<String> projects) {
  String plain(String s) => s.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
  final words = text.split(RegExp(r'\s+'));
  final spoken = {
    for (var i = 0; i < words.length; i++)
      for (var n = 1; n <= 4 && i + n <= words.length; n++)
        plain(words.sublist(i, i + n).join()),
  };
  String? best;
  var bestScore = 0;
  for (final project in projects) {
    final name = plain(project);
    // Kurze Namen müssen genau stimmen.
    final allowed = name.length < 6 ? 0 : name.length ~/ 6;
    for (final candidate in spoken) {
      if ((candidate.length - name.length).abs() > allowed) continue;
      final distance = _distance(candidate, name);
      if (distance > allowed) continue;
      // Der längere Name ist der genauere: saos-yt-apk vor saos-yt.
      final score = name.length * 2 - distance * 3;
      if (score > bestScore) (best, bestScore) = (project, score);
    }
  }
  return best;
}

/// Wie viele Buchstaben sich unterscheiden (Levenshtein).
int _distance(String a, String b) {
  var row = [for (var j = 0; j <= b.length; j++) j];
  for (var i = 1; i <= a.length; i++) {
    final next = [i];
    for (var j = 1; j <= b.length; j++) {
      final change = row[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1);
      next.add([change, row[j] + 1, next[j - 1] + 1].reduce(min));
    }
    row = next;
  }
  return row.last;
}
