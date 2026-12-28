import 'device/phone.dart';
import 'store.dart';

/// Der eine Mensch mit Sonderrechten: darf mit "./todo ..." auf die Liste
/// schreiben und hört beim Sprechen auf Rufnamen.
class Partner {
  Partner({
    this.name = '',
    this.nicknames = _defaultNicknames,
    this._phone = const Phone(),
  });

  final Phone _phone;

  static const _defaultNicknames = 'Schatz, Schatzi, Frau, die Hübsche';

  /// Liest auch `WhatsAppListener.kt`.
  static const _nameKey = 'todoSender';
  static const _nicknamesKey = 'partnerNicknames';

  /// Name wie in den Kontakten und in WhatsApp, leer heißt aus.
  String name;

  /// Mit Beistrich getrennt.
  String nicknames;

  static Future<Partner> load({Phone phone = const Phone()}) async {
    final partner = Partner(phone: phone);
    await partner.reload();
    return partner;
  }

  /// Wenn die andere Seite etwas geändert hat.
  Future<void> reload() async {
    name = await Store.instance.read(_nameKey) ?? '';
    nicknames = await Store.instance.read(_nicknamesKey) ?? _defaultNicknames;
  }

  /// `false`, solange der Zugriff auf Benachrichtigungen fehlt. Android öffnet
  /// dann die Einstellung.
  Future<bool> save(String newName, String newNicknames) async {
    name = newName.trim();
    nicknames = newNicknames.trim();
    await Store.instance.write(_nameKey, name);
    await Store.instance.write(_nicknamesKey, nicknames);
    if (name.isEmpty) return true;
    return _phone.allowNotifications();
  }

  /// "meine Frau" und "der Hübschen" zählen wie "Frau" und "die Hübsche".
  bool isCalled(String spoken) {
    final wanted = _plain(spoken);
    return name.isNotEmpty &&
        wanted.isNotEmpty &&
        nicknames.split(',').map(_plain).contains(wanted);
  }

  static String _plain(String nickname) => nickname
      .trim()
      .toLowerCase()
      .replaceFirst(
        RegExp(r'^(?:(?:mein|dein)(?:e[nmr]?)?|de[rnm]|die|das) '),
        '',
      )
      .replaceFirst(RegExp(r'en$'), 'e');
}
