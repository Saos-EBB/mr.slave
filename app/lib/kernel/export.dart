import 'dart:io';

import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import 'day.dart';

const _channel = MethodChannel('miniclaw/export');

/// Lässt den Speicherort wählen und schreibt eine Kopie der Datenbank dorthin.
/// `false`, wenn abgebrochen wurde.
Future<bool> exportDatabase(Database db) async {
  // Die Transaktion hält andere Schreiber fern, solange die Datei gelesen wird.
  final bytes = await db.transaction(
    (_) => File(db.path).readAsBytes(),
    exclusive: true,
  );
  final saved = await _channel.invokeMethod<bool>('save', {
    'name': 'miniclaw-${Day.today().iso}.db',
    'bytes': bytes,
  });
  return saved ?? false;
}
