import 'package:flutter/widgets.dart';

import '../actions.dart';
import '../day.dart';
import '../entry.dart';
import '../events.dart';
import '../voice/synonyms.dart';
import '../voice/voice.dart';
import 'plugin_db.dart';

/// SQL-Anweisungen einer Schema-Version. Nur eigene Tabellen (`p_<id>_...`).
typedef Migration = List<String>;

/// Zahlenfeld beim Abhaken. Immer optional.
class CompletionField {
  const CompletionField({
    required this.key,
    required this.group,
    required this.label,
    this.decimal = false,
    this.min = 0,
    this.max = 9999,
  });

  /// Schlüssel in den gespeicherten Werten.
  final String key;

  /// Überschrift. Felder mit gleicher Gruppe stehen nebeneinander.
  final String group;
  final String label;
  final bool decimal;
  final num min;
  final num max;
}

/// Text für Anzeige und Vorlesen, dazu das Rückgängigmachen, falls es geht.
/// [details] steht nur am Bildschirm und bleibt stehen, bis es geschlossen wird.
/// [page] geht danach auf und kann beim Schließen eine Meldung zurückgeben.
class VoiceReply {
  const VoiceReply(this.message, {this.undo, this.details, this.page});

  final String message;
  final Future<void> Function()? undo;
  final String? details;
  final Widget? page;
}

/// Beitrag eines Moduls zum Bericht. [lines] wird vorgelesen, [details] steht
/// nur auf der Seite.
typedef ReportPart = ({String title, List<String> lines, String? details});

/// Eigener Sprachbefehl. [pattern] bekommt den Satz ohne Punkt am Ende.
class VoicePattern {
  const VoicePattern(
    this.pattern,
    this.run, {
    this.aloud = false,
    this.unlessEntry = false,
  });

  final RegExp pattern;

  /// Vorlesen ist der Sinn des Befehls, auch wenn die Stimme sonst aus ist.
  final bool aloud;

  /// Mit Tag oder Uhrzeit im Satz ist es ein Eintrag und nicht dieser Befehl.
  final bool unlessEntry;

  /// `null`: doch nicht gemeint, der nächste Befehl ist dran.
  final Future<VoiceReply?> Function(RegExpMatch match, PluginContext context)
  run;
}

/// Alles, was ein Plugin vom Kernel sieht.
class PluginContext {
  const PluginContext({
    required this.entries,
    required this.db,
    required this.changes,
    this.ai,
  });

  final PluginEntries entries;
  final PluginDb db;

  /// Meldet sich nach jeder Änderung an den Daten.
  final Listenable changes;

  /// Lokales Modell am Laptop. Nur bei Sprachbefehlen und nur mit Verbindung.
  final QuestionAnswering? ai;
}

/// Einträge lesen, anlegen, abhaken. Die Quelle ist immer das Plugin.
class PluginEntries {
  const PluginEntries(this._actions, this._pluginId);

  final EntryActions _actions;
  final String _pluginId;

  Future<List<Occurrence>> on(Day day) => _actions.occurrencesOn(day);

  Future<Entry> create(Entry entry) =>
      _actions.createEntry(entry, source: _pluginId);

  Future<void> complete(
    String entryId,
    Day day, {
    Map<String, Object?> value = const {},
  }) => _actions.completeEntry(entryId, day, source: _pluginId, value: value);
}

/// Bessert aus, was die Spracherkennung falsch schreibt.
abstract interface class VoiceCorrector {
  String correct(String heard);

  /// Seite zum Ausbessern. Gibt beim Schließen den gemeinten Satz zurück.
  Widget buildCorrection(String heard);
}

abstract class MiniclawPlugin {
  /// Nur Kleinbuchstaben, z. B. "training".
  String get id;
  String get name;

  /// Nur hinten anfügen, nie ändern: Der Kernel merkt sich, wie viele liefen.
  List<Migration> get migrations => const [];

  /// Eigener Tab, `null` ohne Tab.
  Widget? buildTab(PluginContext context) => null;

  /// Eigene Seite in den Einstellungen, `null` ohne Seite.
  Widget? buildSettings() => null;

  VoiceCorrector? get corrector => null;

  /// Bessert aus, wie Whisper die eigenen Namen schreibt.
  String hear(String heard) => heard;

  /// Felder beim Abhaken. Bekommt den Tag mit, weil eine Serie je nach
  /// Wochentag andere Felder braucht.
  List<CompletionField> completionFields(Occurrence occurrence) => const [];

  List<VoicePattern> get voicePatterns => const [];

  /// Andere Wörter für die eigenen Sprachbefehle.
  List<SpokenAction> get spokenActions => const [];

  /// Was das Modul zum Bericht beiträgt.
  Future<List<ReportPart>> report(PluginContext context) async => const [];

  Future<void> onEvent(KernelEvent event, PluginContext context) async {}
}
