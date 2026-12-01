import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/gas_repository.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/l10n/legal_strings.dart';
import 'package:gazdirect/screens/auth_screen.dart';
import 'package:gazdirect/screens/checkout_screen.dart';
import 'package:gazdirect/screens/distributor_application_screen.dart';
import 'package:gazdirect/screens/profile_screen.dart';
import 'package:gazdirect/screens/rider_application_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppState> _state({AppLanguage language = AppLanguage.en}) async {
  SharedPreferences.setMockInitialValues({});
  final state = AppState(demoMode: true, repository: MockGasRepository());
  state.setLanguage(language);
  return state;
}

/// A tall viewport keeps every profile and form section laid out, so the tests
/// tap the links the way a scrolling customer would reach them.
Future<void> _pump(
  WidgetTester tester,
  AppState state,
  Widget home, {
  Size size = const Size(430, 2600),
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    GazScope(
      state: state,
      // A fresh key gives every pump a new Navigator, so a policy opened by a
      // previous iteration cannot sit on top of the next screen.
      child: MaterialApp(
        key: UniqueKey(),
        theme: AppTheme.light(),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void _expectPolicy(String title, String marker) {
  expect(find.byKey(const ValueKey('legal-screen')), findsOneWidget);
  expect(find.text(title), findsWidgets);
  expect(find.textContaining(marker), findsOneWidget);
}

void main() {
  group('profile legal links', () {
    testWidgets('open every policy in English', (tester) async {
      const cases = [
        ('profile-legal-privacy', 'Privacy Policy', 'We use your phone number'),
        ('profile-legal-terms', 'Terms of Service', 'GazDirect does not sell gas'),
        (
          'profile-legal-cancellation',
          'Cancellation & Refund Policy',
          'Once the rider is on the way, cancellation depends on the depot.',
        ),
      ];

      for (final (key, title, marker) in cases) {
        final state = await _state();
        await _pump(tester, state, const Scaffold(body: ProfileScreen()));
        await _tapKey(tester, key);
        _expectPolicy(title, marker);
      }
    });

    testWidgets('open every policy in French', (tester) async {
      const cases = [
        (
          'profile-legal-privacy',
          'Politique de confidentialité',
          'Nous ne vendons pas les numéros',
        ),
        (
          'profile-legal-terms',
          'Conditions d’utilisation',
          'Les prix sont fixés par le dépôt',
        ),
        (
          'profile-legal-cancellation',
          'Politique d’annulation et de remboursement',
          'Avant que le dépôt ne lance la livraison',
        ),
      ];

      for (final (key, title, marker) in cases) {
        final state = await _state(language: AppLanguage.fr);
        await _pump(tester, state, const Scaffold(body: ProfileScreen()));
        await _tapKey(tester, key);
        _expectPolicy(title, marker);
      }
    });
  });

  group('registration legal links', () {
    testWidgets('customer sign-up opens privacy and terms in both languages', (
      tester,
    ) async {
      var state = await _state();
      await _pump(tester, state, const AuthScreen());
      await _tapKey(tester, 'auth-legal-privacy');
      _expectPolicy('Privacy Policy', 'We use your phone number');

      state = await _state(language: AppLanguage.fr);
      await _pump(tester, state, const AuthScreen());
      await _tapKey(tester, 'auth-legal-terms');
      _expectPolicy('Conditions d’utilisation', 'Les prix sont fixés par le dépôt');
    });

    testWidgets('rider onboarding opens the terms and cancellation policy', (
      tester,
    ) async {
      final state = await _state();
      await _pump(tester, state, const RiderApplicationScreen());
      await _tapKey(tester, 'rider-legal-terms');
      _expectPolicy('Terms of Service', 'GazDirect does not sell gas');

      final french = await _state(language: AppLanguage.fr);
      await _pump(tester, french, const RiderApplicationScreen());
      await _tapKey(tester, 'rider-legal-cancellation');
      _expectPolicy(
        'Politique d’annulation et de remboursement',
        'Avant que le dépôt ne lance la livraison',
      );
    });

    testWidgets('distributor registration opens the privacy policy', (
      tester,
    ) async {
      final state = await _state();
      await _pump(
        tester,
        state,
        const DistributorApplicationScreen(initialCity: 'Buea'),
      );
      await _tapKey(tester, 'distributor-legal-privacy');
      _expectPolicy('Privacy Policy', 'Depots upload shop-front and item photos');
    });

    testWidgets('checkout opens the cancellation policy', (tester) async {
      final state = await _state(language: AppLanguage.fr);
      await _pump(tester, state, const CheckoutScreen());
      await _tapKey(tester, 'checkout-legal-cancellation');
      _expectPolicy(
        'Politique d’annulation et de remboursement',
        'Avant que le dépôt ne lance la livraison',
      );
    });
  });

  group('policy content', () {
    test('every policy is complete in both languages', () {
      const english = LegalStrings(AppLanguage.en);
      const french = LegalStrings(AppLanguage.fr);

      for (final kind in LegalDocumentKind.values) {
        final en = english.document(kind);
        final fr = french.document(kind);

        expect(en.kind, kind);
        expect(fr.kind, kind);
        expect(en.sections.length, greaterThan(7));
        expect(fr.sections.length, en.sections.length);
        expect(en.title, isNot(fr.title));
        expect(en.summary.trim(), isNotEmpty);
        expect(fr.summary.trim(), isNotEmpty);

        for (var i = 0; i < en.sections.length; i++) {
          expect(en.sections[i].heading.trim(), isNotEmpty);
          expect(fr.sections[i].heading.trim(), isNotEmpty);
          expect(en.sections[i].body.length, fr.sections[i].body.length);
          expect(en.sections[i].body.join(' ').trim(), isNotEmpty);
          expect(fr.sections[i].body.join(' ').trim(), isNotEmpty);
        }
      }
    });

    test('the static store-review pages carry both languages', () {
      for (final page in ['privacy', 'terms', 'cancellation']) {
        final html = File('web/$page.html').readAsStringSync();
        expect(html, contains('data-lang-block="en"'));
        expect(html, contains('data-lang-block="fr"'));
        expect(html, contains('support@gazdirect.cm'));
        expect(html, contains('href="legal.css"'));
      }
    });
  });
}
