import 'dart:convert';
import 'dart:io';

import 'package:home_widget/home_widget.dart';

import 'isolates.dart';

/// Kleine Werte außerhalb der Datenbank: Synonyme, Glossar, Partner.
abstract class Store {
  const Store();

  /// Am Handy der Speicher, den auch das Widget und `WhatsAppListener.kt`
  /// lesen. Der Desktop setzt hier seinen eigenen ein.
  static Store instance = const _PhoneStore();

  /// Diese Werte gelten am Handy und am Desktop.
  static const shared = {
    'todoSender',
    'partnerNicknames',
    'glossary',
    'synonyms',
  };

  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class _PhoneStore extends Store {
  const _PhoneStore();

  @override
  Future<String?> read(String key) => HomeWidget.getWidgetData<String>(key);

  @override
  Future<void> write(String key, String value) async {
    await HomeWidget.saveWidgetData(key, value);
    if (Store.shared.contains(key)) ChangePort.remote.notify();
  }
}

/// Eine JSON-Datei. [fixed] kommt von außen und wird nie gespeichert.
class FileStore extends Store {
  FileStore(this._file, {Map<String, String> fixed = const {}})
    : _fixed = {...fixed},
      _values = _file.existsSync()
          ? Map<String, String>.from(
              jsonDecode(_file.readAsStringSync()) as Map,
            )
          : {};

  final File _file;
  final Map<String, String> _fixed;
  final Map<String, String> _values;

  /// Läuft, wenn hier ein gemeinsamer Wert geändert wurde.
  void Function(String key, String value)? onShared;

  @override
  Future<String?> read(String key) async => _fixed[key] ?? _values[key];

  @override
  Future<void> write(String key, String value) async {
    put({key: value});
    if (Store.shared.contains(key)) onShared?.call(key, value);
  }

  /// Wie [write], aber ohne es weiterzusagen.
  void put(Map<String, String> values) {
    for (final MapEntry(:key, :value) in values.entries) {
      (_fixed.containsKey(key) ? _fixed : _values)[key] = value;
    }
    _file.parent.createSync(recursive: true);
    // Erst daneben, damit ein Absturz keine halbe Datei hinterlässt.
    File('${_file.path}.neu')
      ..writeAsStringSync(jsonEncode(_values), flush: true)
      ..renameSync(_file.path);
  }
}
