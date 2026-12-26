import 'package:flutter_test/flutter_test.dart';
import 'package:miniclaw/plugins/glossary/glossary.dart';

void main() {
  final glossary = Glossary(const [
    (heard: 'Haa', meant: 'Hak', whole: false),
    (heard: 'Haa Küche', meant: 'Hak die Küche', whole: false),
    (heard: 'Hak', meant: 'falsch', whole: false),
    (heard: 'Die Milch', meant: 'Merk dir Milch', whole: true),
  ]);

  test('bessert ganze Wörter aus, längste zuerst, nur einmal', () {
    for (final (heard, meant) in const [
      ('Haa Bad ab', 'Hak Bad ab'),
      ('haa küche ab.', 'Hak die Küche ab.'),
      ('Haare schneiden', 'Haare schneiden'),
      ('Die Milch.', 'Merk dir Milch'),
      ('Die Milch ist aus', 'Die Milch ist aus'),
    ]) {
      expect(glossary.correct(heard), meant, reason: heard);
    }
    expect(Glossary().correct('Haa'), 'Haa');
  });

  test('findet die Stelle, die anders ist', () {
    expect(difference('Haa Küche ab.', 'Hak Küche ab'), (
      heard: 'Haa',
      meant: 'Hak',
    ));
    expect(difference('Ruf Schatzi Bär an', 'Ruf Schatz an'), (
      heard: 'Schatzi Bär',
      meant: 'Schatz',
    ));
    expect(difference('Küche ab', 'Hak Küche ab'), isNull);
    expect(difference('Gleich', 'gleich.'), isNull);
  });

  test('häufige Wörter und Zahlen gelten nur für den Satz', () {
    expect(isCommon('die'), isTrue);
    expect(isCommon('um 8'), isTrue);
    expect(isCommon('Haa'), isFalse);
  });
}
