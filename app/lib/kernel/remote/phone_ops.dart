import '../device/phone.dart';
import 'receiver.dart';

/// Was der Desktop am Handy direkt auslösen darf. Anrufen und Senden haben
/// eigene Befehle.
const _allowed = {
  'contacts',
  'messages',
  'allowNotifications',
  'openUrl',
  'openApp',
  'playSearch',
  'mediaKey',
  'setAlarm',
  'setTimer',
};

/// Führt am Handy aus, was am Desktop bestätigt wurde.
class PhoneOps {
  const PhoneOps(this._phone);

  final Phone _phone;

  Future<Object?> run(
    String op,
    Map<String, Object?> args,
    Progress progress,
  ) async {
    switch (op) {
      case 'phone':
        final method = args['method'];
        if (method is! String || !_allowed.contains(method)) {
          throw StateError('Das darf der Desktop nicht: $method');
        }
        return _phone.invoke(
          method,
          (args['args'] as Map?)?.cast<String, Object?>(),
        );
      case 'call':
        await _claim(progress);
        return _phone.invoke('call', {'number': args['number']});
      case 'whatsApp':
        await _sendWhatsApp(args, progress);
        return null;
      default:
        throw StateError('Diese Version kennt den Befehl nicht: $op');
    }
  }

  Future<void> _sendWhatsApp(
    Map<String, Object?> args,
    Progress progress,
  ) async {
    // Steht der Chat noch in den Benachrichtigungen, geht es auch gesperrt.
    if (await _phone.invoke('canReply', args) == true) {
      await _claim(progress);
      if (await _phone.invoke('reply', args) == true) return;
    }
    if (args['group'] == true) {
      // Gruppen haben keine Nummer, der Chat lässt sich nicht sicher öffnen.
      throw StateError(
        'In eine Gruppe geht es nur, solange ihre Benachrichtigung am Handy '
        'steht. Nicht gesendet',
      );
    }
    if (await _phone.invoke('isLocked') == true) {
      if (!await progress('waiting')) throw const Cancelled();
      await _phone.invoke('awaitUnlock');
    }
    await _claim(progress);
    await _phone.invoke('sendWhatsApp', args);
  }

  /// Ab hier lässt es sich nicht mehr abbrechen.
  static Future<void> _claim(Progress progress) async {
    if (!await progress('sending')) throw const Cancelled();
  }
}
