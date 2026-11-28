import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/screens/checkout_screen.dart';
import 'package:gazdirect/screens/home_screen.dart';
import 'package:gazdirect/screens/smart_pin_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:gazdirect/widgets/map_backdrop.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pump(WidgetTester tester, AppState state, Widget screen) async {
  await tester.pumpWidget(
    GazScope(
      state: state,
      child: MaterialApp(theme: AppTheme.light(), home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

FilledButton _confirmButton(WidgetTester tester, String label) =>
    tester.widget<FilledButton>(find.widgetWithText(FilledButton, label));

void main() {
  testWidgets('a pin is priced by the chosen city depot zones, not a city box',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    // Tall surface: the bottom sheet must not cover the map.
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final state = AppState();
    await _pump(tester, state, const SmartPinScreen());

    // Molyko is the default pin: priced, no warning, Confirm enabled.
    expect(find.text('Molyko, Buea'), findsWidgets);
    expect(_confirmButton(tester, 'Confirm Location').onPressed, isNotNull);

    // A pin anywhere else on the map resolves to the nearest Buea zone instead
    // of failing a fixed boundary check.
    final map = tester.getRect(find.byType(MapBackdrop));
    await tester.tapAt(Offset(map.left + 20, map.center.dy));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'We can’t price this spot yet — drop the pin on a neighbourhood a '
        'depot serves.',
      ),
      findsNothing,
    );
    expect(_confirmButton(tester, 'Confirm Location').onPressed, isNotNull);
    expect(find.textContaining('Buea'), findsWidgets);
  });

  testWidgets('a city without a depot zone keeps Confirm blocked',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final state = AppState();
    await state.setCity('Douala');
    await _pump(tester, state, const SmartPinScreen());

    final map = tester.getRect(find.byType(MapBackdrop));
    await tester.tapAt(Offset(map.left + 20, map.center.dy));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'We can’t price this spot yet — drop the pin on a neighbourhood a '
        'depot serves.',
      ),
      findsOneWidget,
    );
    expect(_confirmButton(tester, 'Confirm Location').onPressed, isNull);
  });

  testWidgets('out-of-area notice is translated in French', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final state = AppState(language: AppLanguage.fr);
    await state.setCity('Douala');
    await _pump(tester, state, const SmartPinScreen());

    final map = tester.getRect(find.byType(MapBackdrop));
    await tester.tapAt(Offset(map.left + 20, map.center.dy));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Impossible de chiffrer ce point pour l’instant — placez le repère sur '
        'un quartier desservi par un dépôt.',
      ),
      findsOneWidget,
    );
    expect(_confirmButton(tester, 'Confirmer la position').onPressed, isNull);
  });

  testWidgets('checkout shows the 1-to-1 same-brand swap notice in EN and FR',
      (tester) async {
    final state = AppState();
    await _pump(tester, state, const CheckoutScreen());

    expect(find.text('1-to-1 Exchange'), findsOneWidget);
    expect(
      find.text(
        'Rider swaps your empty Tradex 12.5 KG cylinder for a sealed full '
        'Tradex 12.5 KG cylinder.',
      ),
      findsOneWidget,
    );

    state.setLanguage(AppLanguage.fr);
    await tester.pumpAndSettle();

    expect(find.text('Échange 1 contre 1'), findsOneWidget);
    expect(
      find.text(
        'Le livreur récupère votre bouteille Tradex 12.5 KG vide et vous '
        'remet une bouteille Tradex 12.5 KG pleine et scellée.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('EN | FR pill switches home copy', (tester) async {
    final state = AppState();
    await _pump(tester, state, const Scaffold(body: HomeScreen()));

    expect(find.text('Running low?'), findsNothing);
    expect(find.text('Tradex (12.5 KG)'), findsWidgets);

    await tester.tap(find.text('FR'));
    await tester.pumpAndSettle();

    expect(find.text('Actions rapides'), findsOneWidget);

    await tester.tap(find.text('EN'));
    await tester.pumpAndSettle();

    expect(find.text('Running low?'), findsNothing);
  });
}
