import 'package:flutter_test/flutter_test.dart';
import 'package:miniclaw/main.dart';

void main() {
  testWidgets('App startet', (tester) async {
    await tester.pumpWidget(const MiniclawApp());
    expect(find.text('miniclaw'), findsOneWidget);
  });
}
