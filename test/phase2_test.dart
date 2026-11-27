import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/l10n/language_store.dart';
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
  testWidgets('pin outside Buea & Limbe is blocked until a covered pin is set',
      (tester) async {
    // Tall surface: the bottom sheet must not cover the Limbe half of the map.
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final state = AppState();
    await _pump(tester, state, const SmartPinScreen());

    // The map's left edge sits west of both service areas (Douala side).
    var map = tester.getRect(find.byType(MapBackdrop));
    await tester.tapAt(Offset(map.left + 20, map.center.dy));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'GazDirect currently delivers only in Buea & Limbe — expanding soon!',
      ),
      findsOneWidget,
    );
    expect(_confirmButton(tester, 'Confirm Location').onPressed, isNull);

    // A Limbe pin must re-enable the guardrail.
    map = tester.getRect(find.byType(MapBackdrop));
    await tester.tapAt(
      Offset(map.left + map.width * 0.32, map.top + map.height * 0.78),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'GazDirect currently delivers only in Buea & Limbe — expanding soon!',
      ),
      findsNothing,
    );
    expect(_confirmButton(tester, 'Confirm Location').onPressed, isNotNull);
    expect(find.textContaining('Limbe'), findsWidgets);
  });

  testWidgets('out-of-area notice is translated in French', (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final state = AppState(language: AppLanguage.fr);
    await _pump(tester, state, const SmartPinScreen());

    final map = tester.getRect(find.byType(MapBackdrop));
    await tester.tapAt(Offset(map.left + 20, map.center.dy));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'GazDirect livre actuellement uniquement à Buea et Limbe — '
        'd’autres zones arrivent bientôt !',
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

  testWidgets('EN | FR pill switches home copy and persists the choice',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    await _pump(tester, state, const Scaffold(body: HomeScreen()));

    expect(find.text('Running low?'), findsOneWidget);

    await tester.tap(find.text('FR'));
    await tester.pumpAndSettle();

    expect(find.text('Bientôt à court ?'), findsOneWidget);
    expect(find.text('Commande rapide'), findsOneWidget);
    expect(find.text('Actions rapides'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(LanguageStore.storageKey), 'fr');

    await tester.tap(find.text('EN'));
    await tester.pumpAndSettle();

    expect(find.text('Running low?'), findsOneWidget);
    expect(prefs.getString(LanguageStore.storageKey), 'en');
  });
}
