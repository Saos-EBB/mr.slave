import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import 'kernel/actions.dart';
import 'kernel/database.dart';
import 'kernel/export.dart';
import 'kernel/seed.dart';
import 'kernel/ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = await openKernelDatabase(
    databaseFactory,
    '${await getDatabasesPath()}/miniclaw.db',
  );
  final actions = EntryActions(db);
  await actions.seed(
    parseSeed(await rootBundle.loadString('assets/seed.json')),
  );
  runApp(MiniclawApp(actions: actions, onExport: () => exportDatabase(db)));
}
