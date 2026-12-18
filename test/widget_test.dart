import 'package:flutter_test/flutter_test.dart';
import 'package:vaultora/main.dart';

void main() {
  testWidgets('Vaultora app starts', (tester) async {
    await tester.pumpWidget(const VaultoraApp());
    expect(find.text('VAULTORA'), findsOneWidget);
  });
}
