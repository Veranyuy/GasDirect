import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/auth_service.dart';
import 'package:gazdirect/data/customer_profile.dart';
import 'package:gazdirect/data/offline_cache.dart';
import 'package:gazdirect/data/onboarding_store.dart';
import 'package:gazdirect/data/payment_prefs.dart';
import 'package:gazdirect/data/usage_survey_store.dart';
import 'package:gazdirect/screens/auth_screen.dart';
import 'package:gazdirect/screens/profile_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Signs in as the account under test and records whether its deletion was
/// asked for, refusing like the database does when asked to.
class _AccountGateway extends AuthGateway {
  _AccountGateway({this.refusal});

  final Object? refusal;
  int deletions = 0;
  bool signedOut = false;

  @override
  Future<AuthAccount> signIn({
    required String email,
    required String password,
  }) async => AuthAccount(email: email.trim().toLowerCase());

  @override
  Future<AuthAccount> signUp({
    required String name,
    required String phone,
    required String email,
    required String password,
  }) async => AuthAccount(email: email.trim().toLowerCase());

  @override
  Future<void> signOut() async => signedOut = true;

  @override
  Future<void> deleteAccount() async {
    deletions++;
    final problem = refusal;
    if (problem != null) throw problem;
  }
}

Future<AppState> _signedIn(_AccountGateway auth) async {
  final state = AppState(demoMode: true, auth: auth);
  await state.signInAccount(email: 'nadege@example.com', password: 'secret123');
  await state.updateCustomerName('Nadege Enow');
  await state.updateCustomerPhone('671234567');
  return state;
}

Future<void> _pumpProfile(WidgetTester tester, AppState state) async {
  await tester.binding.setSurfaceSize(const Size(420, 1800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    GazScope(
      state: state,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(body: ProfileScreen()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('closing the account', () {
    test(
      'removes the signed-in customer and everything kept on the device',
      () async {
        // Keys an earlier session left on the device.
        SharedPreferences.setMockInitialValues({
          UsageSurveyStore.storageKey: '{}',
          UsageSurveyStore.skippedKey: true,
          OfflineCache.storageKey: '{"orders":[]}',
        });
        final auth = _AccountGateway();
        final state = await _signedIn(auth);
        expect(state.isSignedIn, isTrue);
        expect(state.orders, isNotEmpty);

        await state.deleteAccount();

        expect(auth.deletions, 1);
        expect(state.isSignedIn, isFalse);
        expect(state.sessionMode, isNull);
        expect(state.customerName, '');
        expect(state.paymentPhone, '');
        expect(state.orders, isEmpty);
        expect(state.landmark, '');
        expect(await SessionStore.mode(), isNull);

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString(CustomerProfile.nameKey), isNull);
        expect(prefs.getString(PaymentPrefs.storageKey), isNull);
        expect(prefs.getString(UsageSurveyStore.storageKey), isNull);
        expect(prefs.getBool(UsageSurveyStore.skippedKey), isNull);
        expect(prefs.getString(OfflineCache.storageKey), isNull);
      },
    );

    test('a refused deletion keeps the session and its details', () async {
      final auth = _AccountGateway(
        refusal: const AccountDeletionException(
          AccountDeletionFailure.activeDelivery,
        ),
      );
      final state = await _signedIn(auth);

      await expectLater(
        state.deleteAccount(),
        throwsA(
          isA<AccountDeletionException>().having(
            (error) => error.failure,
            'failure',
            AccountDeletionFailure.activeDelivery,
          ),
        ),
      );

      expect(state.isSignedIn, isTrue);
      expect(state.customerName, 'Nadege Enow');
      expect(state.paymentPhone, '671234567');
      expect(auth.signedOut, isFalse);
    });
  });

  testWidgets('the profile asks before deleting and returns to sign up', (
    tester,
  ) async {
    final auth = _AccountGateway();
    final state = await _signedIn(auth);
    await _pumpProfile(tester, state);

    final row = find.byKey(const ValueKey('profile-delete-account'));
    expect(row, findsOneWidget);

    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('delete-account-dialog')), findsOneWidget);

    // Keeping the account does nothing at all.
    await tester.tap(find.byKey(const ValueKey('delete-account-keep')));
    await tester.pumpAndSettle();
    expect(auth.deletions, 0);
    expect(state.isSignedIn, isTrue);

    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('delete-account-confirm')));
    await tester.pumpAndSettle();

    expect(auth.deletions, 1);
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(state.isSignedIn, isFalse);
    expect(find.text('Your account has been deleted.'), findsOneWidget);
  });

  testWidgets('a refusal is explained and the profile stays put', (
    tester,
  ) async {
    final auth = _AccountGateway(
      refusal: const AccountDeletionException(
        AccountDeletionFailure.linkedAccount,
      ),
    );
    final state = await _signedIn(auth);
    await _pumpProfile(tester, state);

    final row = find.byKey(const ValueKey('profile-delete-account'));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('delete-account-confirm')));
    await tester.pumpAndSettle();

    expect(find.byType(AuthScreen), findsNothing);
    expect(state.isSignedIn, isTrue);
    expect(
      find.text(
        'This account runs a depot or a rider profile, or is on the admin '
        'team. Contact support to close it.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a guest has no account to delete', (tester) async {
    final state = AppState(demoMode: true);
    await state.continueAsGuest();
    await _pumpProfile(tester, state);

    expect(find.byKey(const ValueKey('profile-delete-account')), findsNothing);
  });
}
