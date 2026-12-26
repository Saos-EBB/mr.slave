import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../../kernel/device/phone.dart';
import '../../kernel/voice/voice.dart';

/// Schreibt Sprachnachrichten von WhatsApp auf. Die Benachrichtigung sagt nur,
/// dass eine da ist und wie lang sie dauert. Den Ton legt WhatsApp als Datei
/// ohne Absender ab, zusammen gehört, was in Länge und Uhrzeit passt.
class VoiceNotes {
  VoiceNotes({required this._phone, required this._transcribe, Directory? root})
    : _root = root ?? Directory('/sdcard/WhatsApp/Media/WhatsApp Voice Notes');

  final Phone _phone;
  final Future<String> Function(Uint8List audio) _transcribe;
  final Directory _root;
  final _texts = <String, String>{};

  /// "🎤 Hat eine Sprachnachricht gesendet (0:04)" oder "🎤 Voice message".
  static final _voice = RegExp(
    r'^(?:🎤|(?:Sprachnachricht|Voice message)\b)(?:\D*(\d+):(\d\d))?',
    caseSensitive: false,
    unicode: true,
  );

  /// Die Uhren von WhatsApp und Handy gehen nicht ganz gleich.
  static const _early = Duration(minutes: 1);

  /// So schnell ist die Datei da, wenn die Länge fehlt.
  static const _close = Duration(minutes: 10);

  /// Von zwei gleich langen Dateien gilt die nähere. Liegen beide fast gleich
  /// nah, ist es nicht sicher.
  static const _clear = Duration(seconds: 15);

  static bool isVoice(PhoneMessage message) =>
      message.app == MessageApp.whatsApp && _voice.hasMatch(message.text);

  /// [messages] mit dem Gesagten statt "Sprachnachricht (0:12)". [all] sind
  /// alle bekannten Nachrichten, damit jede Datei nur einmal vergeben wird.
  Future<List<PhoneMessage>> writeOut(
    List<PhoneMessage> messages,
    List<PhoneMessage> all,
  ) async {
    if (!messages.any(isVoice)) return messages;
    final Map<PhoneMessage, _Found> found;
    try {
      await _phone.allowStorage();
      found = await _assign(all.where(isVoice).toList());
    } on PlatformException catch (e) {
      return _explain(messages, e.message ?? 'nicht lesbar');
    } on FileSystemException {
      return _explain(messages, 'nicht lesbar');
    }
    return [
      for (final message in messages)
        isVoice(message)
            ? _withText(message, await _text(found[message]))
            : message,
    ];
  }

  List<PhoneMessage> _explain(List<PhoneMessage> messages, String why) => [
    for (final message in messages)
      isVoice(message) ? _withText(message, 'Sprachnachricht. $why') : message,
  ];

  static PhoneMessage _withText(PhoneMessage m, String text) =>
      (app: m.app, sender: m.sender, text: text, time: m.time, isNew: m.isNew);

  Future<String> _text(_Found? found) async {
    if (found == null) return 'Sprachnachricht. Die Datei ist noch nicht da';
    final path = found.file.path;
    try {
      final text = _texts[path] ??= await _transcribe(
        await found.file.readAsBytes(),
      );
      if (text.isEmpty) return 'Sprachnachricht. Nichts zu verstehen';
      return found.isSure
          ? 'Sprachnachricht: $text'
          : 'Sprachnachricht, Absender nicht sicher: $text';
    } on VoiceException catch (e) {
      return 'Sprachnachricht. ${e.message}';
    } on FileSystemException {
      return 'Sprachnachricht. Die Datei ist nicht lesbar';
    }
  }

  Future<Map<PhoneMessage, _Found>> _assign(List<PhoneMessage> voices) async {
    final byTime = [...voices]..sort((a, b) => a.time.compareTo(b.time));
    final files = await _files(byTime.first.time.subtract(_early));
    final used = <String>{};
    final found = <PhoneMessage, _Found>{};
    for (final message in byTime) {
      final m = _voice.firstMatch(message.text)!;
      final length = m[1] == null
          ? null
          : Duration(minutes: int.parse(m[1]!), seconds: int.parse(m[2]!));
      Duration away(_AudioFile file) =>
          file.time.difference(message.time).abs();
      final fitting = [
        for (final file in files)
          if (!used.contains(file.file.path) &&
              _fits(file, message.time, length))
            file,
      ]..sort((a, b) => away(a).compareTo(away(b)));
      final best = fitting.firstOrNull;
      if (best == null) continue;
      used.add(best.file.path);
      found[message] = (
        file: best.file,
        isSure: fitting.length == 1 || away(fitting[1]) - away(best) > _clear,
      );
    }
    return found;
  }

  static bool _fits(_AudioFile file, DateTime sent, Duration? length) {
    final delay = file.time.difference(sent);
    if (delay < -_early) return false;
    // Ohne Länge zählt nur, was gleich danach kam.
    if (length == null) return delay < _close;
    final actual = file.length;
    return actual != null &&
        (actual - length).abs() < const Duration(milliseconds: 1500);
  }

  /// Dateien seit [since], älteste zuerst. WhatsApp hat einen Ordner pro Woche.
  Future<List<_AudioFile>> _files(DateTime since) async {
    final files = <_AudioFile>[];
    await for (final week in _root.list()) {
      if (week is! Directory || (await week.stat()).modified.isBefore(since)) {
        continue;
      }
      await for (final file in week.list()) {
        if (file is! File || !file.path.endsWith('.opus')) continue;
        final time = (await file.stat()).modified;
        if (time.isBefore(since)) continue;
        files.add((
          file: file,
          time: time,
          length: opusLength(await file.readAsBytes()),
        ));
      }
    }
    return files..sort((a, b) => a.time.compareTo(b.time));
  }
}

typedef _AudioFile = ({File file, DateTime time, Duration? length});
typedef _Found = ({File file, bool isSure});

/// Länge einer Ogg-Opus-Datei: Die letzte Seite zählt die Töne bis zum Ende,
/// bei Opus immer 48000 pro Sekunde.
Duration? opusLength(Uint8List bytes) {
  const header = 14;
  for (var i = bytes.length - header; i >= 0; i--) {
    if (bytes[i] == 0x4f &&
        bytes[i + 1] == 0x67 &&
        bytes[i + 2] == 0x67 &&
        bytes[i + 3] == 0x53) {
      final samples = ByteData.sublistView(
        bytes,
        i + 6,
        i + header,
      ).getInt64(0, Endian.little);
      return samples < 0 ? null : Duration(milliseconds: samples ~/ 48);
    }
  }
  return null;
}
