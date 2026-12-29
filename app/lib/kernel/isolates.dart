import 'dart:isolate';
import 'dart:ui';

/// Am Handy laufen App, Hintergrund und Desktop-Empfänger getrennt, aber mit
/// derselben Datenbank. So sagen sie einander, dass sich etwas geändert hat.
enum ChangePort {
  app('miniclaw/reload'),
  remote('miniclaw/remote');

  const ChangePort(this._name);
  final String _name;

  void listen(void Function() onChange) {
    final port = ReceivePort()..listen((_) => onChange());
    IsolateNameServer.removePortNameMapping(_name);
    IsolateNameServer.registerPortWithName(port.sendPort, _name);
  }

  /// Tut nichts, wenn niemand zuhört.
  void notify() => IsolateNameServer.lookupPortByName(_name)?.send(null);
}
