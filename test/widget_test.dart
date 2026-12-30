import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Widget test baseline smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: Text('Warrio Tracker Test'))),
      ),
    );

    expect(find.text('Warrio Tracker Test'), findsOneWidget);
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
