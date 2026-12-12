import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoopfinder/widgets/court_pin.dart';

void main() {
  testWidgets('court pin shows GYM for indoor courts', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Center(child: CourtPin(selected: false, indoor: true)),
      ),
    ));
    expect(find.text('GYM'), findsOneWidget);
  });
}
