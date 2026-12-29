import 'package:flutter/services.dart';

import '../device/phone.dart';
import '../voice/voice.dart';
import 'desktop_link.dart';

/// Das Handy, vom Desktop aus bedient.
class RemotePhone extends Phone {
  const RemotePhone(this.link);

  final DesktopLink link;

  @override
  DesktopLink get direct => link;

  @override
  Future<Object?> invoke(String method, [Map<String, Object?>? args]) async {
    try {
      return await link.call('phone', {'method': method, 'args': args});
    } on VoiceException catch (e) {
      // So melden sich auch Fehler von Android.
      throw PlatformException(code: 'remote', message: e.message);
    }
  }
}
