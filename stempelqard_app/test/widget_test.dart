import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stempelqard_app/models/stamp_card.dart';
import 'package:stempelqard_app/ui/widgets/stamp_card_tile.dart';

void main() {
  testWidgets('stamp card renders merchant and progress', (tester) async {
    const card = StampCard(
      id: 'test-card',
      merchantId: 'kaffeeplatz',
      merchantName: 'Kaffeeplatz',
      productName: 'Cappuccino',
      description: 'Test',
      status: 'active',
      stampCount: 4,
      stampGoal: 10,
      backgroundColor: Colors.red,
      foregroundColor: Colors.white,
      icon: Icons.local_cafe_rounded,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: StampCardTile(card: card, onTap: () {})),
      ),
    );

    expect(find.text('Kaffeeplatz'), findsOneWidget);
    expect(find.text('Cappuccino'), findsOneWidget);
    expect(find.text('4/10'), findsOneWidget);
  });
}
