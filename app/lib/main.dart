import 'package:material_ui/material_ui.dart';

void main() => runApp(const MiniclawApp());

class MiniclawApp extends StatelessWidget {
  const MiniclawApp({super.key});

  @override
  Widget build(BuildContext context) => const MaterialApp(
    title: 'miniclaw',
    home: Scaffold(body: Center(child: Text('miniclaw'))),
  );
}
