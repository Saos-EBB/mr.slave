import '../partner.dart';
import 'phone.dart';

/// Findet Kontakte so, wie man sie ausspricht.
class Contacts {
  const Contacts(this._phone, this._partner);

  final Phone _phone;
  final Partner _partner;

  Future<List<Contact>> find(String spoken) async =>
      findIn(await _phone.contacts(), spoken);

  /// Für mehrere Versuche hintereinander, das Laden dauert.
  List<Contact> findIn(List<Contact> contacts, String spoken) =>
      findContact(contacts, _savedName(spoken));

  /// Ob [spoken] in [name] vorkommt, etwa "Anna" in "Anna (Gruppe Ball)".
  bool isNamed(String name, String spoken) =>
      name.toLowerCase().contains(_savedName(spoken).toLowerCase());

  String _savedName(String spoken) =>
      _partner.isCalled(spoken) ? _partner.name : spoken;

  /// Einen Namen wie "<3" kann niemand vorlesen.
  String spokenName(String name) =>
      _partner.nicknames.isNotEmpty &&
          name.toLowerCase() == _partner.name.toLowerCase()
      ? _partner.nicknames.split(',').first.trim()
      : name;

  static String unclear(String spoken, List<Contact> found) => found.isEmpty
      ? 'Kein Kontakt gefunden: $spoken'
      : 'Nicht eindeutig: ${found.map((c) => c.name).join(', ')}';
}

/// Genauer Name vor Teilen davon. Pro Name nur die erste Nummer.
List<Contact> findContact(List<Contact> contacts, String spoken) {
  Set<String> words(String s) => s
      .toLowerCase()
      .split(RegExp(r'[\s-]+'))
      .where((w) => w.isNotEmpty)
      .toSet();
  final byName = <String, Contact>{};
  for (final contact in contacts) {
    byName.putIfAbsent(contact.name.toLowerCase(), () => contact);
  }
  if (byName[spoken.toLowerCase()] case final exact?) return [exact];
  final wanted = words(spoken);
  if (wanted.isEmpty) return [];
  return [
    for (final contact in byName.values)
      if (words(contact.name).containsAll(wanted)) contact,
  ];
}

/// Für wa.me: nur Ziffern mit Landesvorwahl, ohne Vorwahl gilt Österreich.
String internationalNumber(String number) {
  final digits = number.replaceAll(RegExp(r'\D'), '');
  if (number.trimLeft().startsWith('+')) return digits;
  if (digits.startsWith('00')) return digits.substring(2);
  return digits.startsWith('0') ? '43${digits.substring(1)}' : digits;
}
