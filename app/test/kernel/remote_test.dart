import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miniclaw/kernel/actions.dart';
import 'package:miniclaw/kernel/database.dart';
import 'package:miniclaw/kernel/day.dart';
import 'package:miniclaw/kernel/device/phone.dart';
import 'package:miniclaw/kernel/entry.dart';
import 'package:miniclaw/kernel/plugin/plugin_db.dart';
import 'package:miniclaw/kernel/plugin/plugin_host.dart';
import 'package:miniclaw/kernel/remote/desktop_link.dart';
import 'package:miniclaw/kernel/remote/entry_ops.dart';
import 'package:miniclaw/kernel/remote/phone_ops.dart';
import 'package:miniclaw/kernel/remote/receiver.dart';
import 'package:miniclaw/kernel/remote/snapshot.dart';
import 'package:miniclaw/kernel/store.dart';
import 'package:miniclaw/kernel/voice/voice.dart';
import 'package:miniclaw/kernel/voice/voice_commands.dart';
import 'package:miniclaw/plugins/training/training_plugin.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:timezone/timezone.dart' as tz;

// Derselbe Briefkasten, der am Laptop läuft.
// ignore: avoid_relative_lib_imports
import '../../../voice-server/lib/remote.dart' as server;

class _MemoryStore extends Store {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

/// Das Handy: gesperrt oder nicht, mit oder ohne Benachrichtigung.
class _Phone extends Phone {
  final calls = <String>[];
  var locked = false;
  var chatOpen = false;
  final unlocked = Completer<void>();

  @override
  Future<Object?> invoke(String method, [Map<String, Object?>? args]) async {
    switch (method) {
      case 'canReply':
        return chatOpen;
      case 'isLocked':
        return locked;
      case 'awaitUnlock':
        await unlocked.future;
      case 'reply':
        calls.add('reply ${args!['text']}');
        return true;
      default:
        calls.add('$method ${args?['text'] ?? args?['number'] ?? ''}'.trim());
    }
    return null;
  }
}

void main() {
  sqfliteFfiInit();
  final day = Day(2027, 1, 5);
  late server.Remote mailbox;
  late Database phoneDb;
  late Database desktopDb;
  late EntryActions phoneActions;
  late RemoteActions desktop;
  late DesktopLink link;
  late Receiver receiver;
  late _Phone phone;
  late _MemoryStore phoneStore;
  late PluginHost desktopPlugins;
  late Directory folder;
  var broken = false;

  Future<Map<String, Object?>> send(
    String path,
    Map<String, Object?> body,
  ) async {
    if (broken) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      throw const VoiceException('weg');
    }
    final id = body['id'] as String? ?? '';
    switch (path) {
      case 'send':
        final ttl = body['ttl'] as int?;
        return mailbox
            .send(
              id,
              body['op']! as String,
              body['args'],
              ttl == null ? null : const Duration(milliseconds: 600),
            )
            .toJson();
      case 'result':
        return (await mailbox.result(id, body['known'] as String?))?.toJson() ??
            {'status': 'gone'};
      case 'cancel':
        return mailbox.cancel(id)!.toJson();
      case 'next':
        final c = await mailbox.next(
          (body['active']! as List).cast<String>().toSet(),
        );
        return {
          'hasState': mailbox.hasState,
          if (c != null) 'command': {'id': c.id, 'op': c.op, 'args': c.args},
        };
      case 'update':
        return {
          'ok': mailbox.update(
            id,
            server.RemoteStatus.values.byName(body['status']! as String),
            result: body['result'],
            error: body['error'] as String?,
          ),
        };
      case 'push':
        mailbox.push(body['state']!);
        return {};
      default:
        return mailbox.pull(body['revision'] as int?);
    }
  }

  Future<void> until(FutureOr<bool> Function() ready) async {
    for (var i = 0; i < 400; i++) {
      if (await ready()) return;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    fail('Zeit abgelaufen');
  }

  Future<List<String>> titles(EntryActions actions) async => [
    for (final o in await actions.occurrencesOn(day))
      '${o.entry.title}${o.done ? ' ok' : ''}',
  ];

  Receiver newReceiver() => Receiver(
    send: send,
    change: (op, args) async {
      if (op == 'insert' || op == 'remove') {
        return PluginDb.replay(phoneDb, op, args);
      }
      await runEntryOp(phoneActions, op, args);
    },
    act: PhoneOps(phone).run,
    snapshot: () => readSnapshot(phoneDb, phoneStore),
    store: phoneStore,
    pause: const Duration(milliseconds: 10),
  );

  setUp(() async {
    broken = false;
    folder = await Directory.systemTemp.createTemp('miniclaw-test');
    mailbox = server.Remote(wait: const Duration(milliseconds: 100));
    Future<Database> open() => openKernelDatabase(
      databaseFactoryFfi,
      '${folder.path}/${EntryActions.newId()}.db',
    );
    phoneDb = await open();
    desktopDb = await open();
    phoneActions = EntryActions(phoneDb);
    await PluginHost.start(phoneDb, phoneActions, [TrainingPlugin()]);
    phone = _Phone();
    phoneStore = _MemoryStore();
    link = DesktopLink(
      send: send,
      outboxFile: File('${folder.path}/outbox.json'),
      onState: (state) async {
        await writeSnapshot(desktopDb, state);
        desktop.reload();
      },
      retry: const Duration(milliseconds: 10),
    );
    desktop = RemoteActions(
      desktopDb,
      <T>(op, args, local) => link.mirror<T>('data.$op', args, local),
    );
    desktopPlugins = await PluginHost.start(desktopDb, desktop, [
      TrainingPlugin(),
    ], mirror: (op, args, local) => link.mirror('data.$op', args, local));
    receiver = newReceiver();
    addTearDown(() async {
      receiver.close();
      link.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await phoneDb.close();
      await desktopDb.close();
      await folder.delete(recursive: true);
    });
  });

  void startBoth() {
    unawaited(receiver.run());
    link.start();
  }

  test('Eintrag vom Handy steht am Desktop, und umgekehrt', () async {
    startBoth();
    await phoneActions.createEntry(
      Entry(title: 'Handy', date: day),
      source: 'tipp',
    );
    await receiver.push();
    await until(() async => (await titles(desktop)).contains('Handy'));
    expect(link.isOnline, isTrue);

    await desktop.createEntry(
      Entry(title: 'Desktop', date: day),
      source: 'tipp',
    );
    // Am Desktop sofort, ohne aufs Handy zu warten.
    expect(await titles(desktop), ['Desktop', 'Handy']);
    await until(() => link.pending == 0);
    expect(await titles(phoneActions), ['Desktop', 'Handy']);
  });

  test('Abhaken und gleich rückgängig, auf beiden Seiten', () async {
    startBoth();
    final entry = await desktop.createEntry(
      Entry(title: 'A', date: day),
      source: 'tipp',
    );
    await desktop.completeEntry(entry.id, day, source: 'tipp');
    expect(await titles(desktop), ['A ok']);
    expect(await desktop.undoLast(), isTrue);
    await until(() => link.pending == 0);
    expect(link.error, isNull);
    expect(await titles(phoneActions), ['A']);
    expect(await titles(desktop), ['A']);
  });

  test('Handy weg: Änderung bleibt, auch über einen Neustart', () async {
    broken = true;
    link.start();
    await desktop.createEntry(
      Entry(title: 'Offline', date: day),
      source: 'x',
    );
    expect(await titles(desktop), ['Offline']);
    link.dispose();
    link = DesktopLink(
      send: send,
      outboxFile: File('${folder.path}/outbox.json'),
      onState: (state) => writeSnapshot(desktopDb, state),
      retry: const Duration(milliseconds: 10),
    );
    expect(link.pending, 1);
    broken = false;
    startBoth();
    await until(() => link.pending == 0);
    expect(await titles(phoneActions), ['Offline']);
  });

  test('Neustart vom Voice-Server führt nichts doppelt aus', () async {
    startBoth();
    await desktop.createEntry(
      Entry(title: 'Einmal', date: day),
      source: 'x',
    );
    await until(() async => (await titles(phoneActions)).isNotEmpty);
    mailbox = server.Remote(wait: const Duration(milliseconds: 100));
    await until(() => link.pending == 0);
    expect(await titles(phoneActions), ['Einmal']);
  });

  test('Training vom Desktop: Satz und Rückgängig', () async {
    startBoth();
    final commands = VoiceCommands(desktop, desktopPlugins);
    final outcome = await commands.run(
      'Training Bankdrücken 3 mal 8 mit 60',
      tz.TZDateTime.now(vienna),
    );
    await until(() => link.pending == 0);
    expect(await phoneDb.query('p_training_set'), hasLength(1));
    await (outcome as VoiceDone).undo!();
    await until(() => link.pending == 0);
    expect(await phoneDb.query('p_training_set'), isEmpty);
    expect(await desktopDb.query('p_training_set'), isEmpty);
  });

  group('WhatsApp', () {
    const args = {'name': 'Mama', 'number': '43664', 'text': 'Hallo'};

    test('entsperrt: geht sofort raus', () async {
      startBoth();
      await link.call('whatsApp', args);
      expect(phone.calls, ['sendWhatsApp Hallo']);
    });

    test('Gruppe: nur als Antwort auf die Benachrichtigung', () async {
      startBoth();
      final group = {...args, 'group': true};
      await expectLater(
        link.call('whatsApp', group),
        throwsA(isA<VoiceException>()),
      );
      expect(phone.calls, isEmpty);
      phone.chatOpen = true;
      await link.call('whatsApp', group);
      expect(phone.calls, ['reply Hallo']);
    });

    test('gesperrt mit offener Benachrichtigung: als Antwort', () async {
      phone
        ..locked = true
        ..chatOpen = true;
      startBoth();
      await link.call('whatsApp', args);
      expect(phone.calls, ['reply Hallo']);
    });

    test('gesperrt: wartet und sendet nach dem Entsperren', () async {
      phone.locked = true;
      startBoth();
      final seen = <String>[];
      final sent = link.call('whatsApp', args, onStatus: (_, s) => seen.add(s));
      await until(() => seen.contains('waiting'));
      expect(phone.calls, isEmpty);
      // Andere Befehle gehen in der Zwischenzeit durch.
      await link.call('phone', {'method': 'mediaKey', 'args': null});
      phone.unlocked.complete();
      await sent;
      expect(phone.calls, ['mediaKey', 'sendWhatsApp Hallo']);
    });

    test('abgebrochen: geht auch nach dem Entsperren nicht raus', () async {
      phone.locked = true;
      startBoth();
      String? waiting;
      final sent = link.call(
        'whatsApp',
        args,
        onStatus: (id, s) => s == 'waiting' ? waiting = id : null,
      );
      final failed = expectLater(sent, throwsA(isA<VoiceException>()));
      await until(() => waiting != null);
      await link.cancel(waiting!);
      await failed;
      phone.unlocked.complete();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(phone.calls, isEmpty);
    });

    test('Handy weg: Fehler, und später passiert nichts mehr', () async {
      link.start();
      await expectLater(
        link.call('whatsApp', args),
        throwsA(
          isA<VoiceException>().having(
            (e) => e.message,
            'message',
            contains('nicht erreichbar'),
          ),
        ),
      );
      unawaited(receiver.run());
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(phone.calls, isEmpty);
    });
  });

  test('Der Desktop darf nur, was erlaubt ist', () async {
    startBoth();
    await expectLater(
      link.call('phone', {'method': 'sendWhatsApp', 'args': null}),
      throwsA(isA<VoiceException>()),
    );
    expect(phone.calls, isEmpty);
  });

  test('Andere Version am Handy: Stand bleibt unverändert', () async {
    await expectLater(
      writeSnapshot(desktopDb, {'version': 99, 'tables': <String, Object?>{}}),
      throwsA(isA<FormatException>()),
    );
  });

  test('Fehler von Android kommen als Text an', () async {
    final failing = Receiver(
      send: send,
      change: (_, _) async {},
      act: (_, _, _) async =>
          throw PlatformException(code: 'x', message: 'Kein Recht'),
      snapshot: () => readSnapshot(phoneDb, phoneStore),
      store: phoneStore,
      pause: const Duration(milliseconds: 10),
    );
    addTearDown(failing.close);
    unawaited(failing.run());
    await expectLater(
      link.call('call', {'number': '1'}),
      throwsA(
        isA<VoiceException>().having((e) => e.message, 'm', 'Kein Recht'),
      ),
    );
  });
}
