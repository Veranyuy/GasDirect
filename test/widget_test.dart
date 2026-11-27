import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/screens/home_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';

void main() {
  testWidgets('home screen leads with cylinders when the survey was skipped',
      (tester) async {
    final state = AppState();
    await tester.pumpWidget(
      GazScope(
        state: state,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: HomeScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Running low?'), findsNothing);
    expect(find.byKey(const ValueKey('smart-gas-card')), findsNothing);
    expect(find.text('Tradex (12.5 KG)'), findsWidgets);
    expect(find.text('Quick Actions'), findsOneWidget);
    expect(find.text('Swap Refill'), findsWidgets);
    expect(find.byType(TextField), findsOneWidget);
  });
}
