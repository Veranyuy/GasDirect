import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/config/admin_config.dart';
import 'package:gazdirect/data/admin_service.dart';
import 'package:gazdirect/data/auth_service.dart';
import 'package:gazdirect/data/onboarding_store.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/models/admin_user.dart';
import 'package:gazdirect/screens/auth_screen.dart';
import 'package:gazdirect/screens/main_shell.dart';
import 'package:gazdirect/screens/onboarding_screen.dart';
import 'package:gazdirect/screens/profile_screen.dart';
import 'package:gazdirect/screens/splash_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Accepts any valid form and reports the email it was given.
class _FakeAuth implements AuthGateway {
  _FakeAuth({this.failure});

  final AuthFailure? failure;
  String? signedIn;

  @override
  Future<AuthAccount> signIn({
    required String email,
    required String password,
  }) async {
    final problem = failure;
    if (problem != null) throw AuthFailureException(problem);
    signedIn = email.trim().toLowerCase();
    return AuthAccount(email: signedIn!);
  }

  @override
  Future<AuthAccount> signUp({
    required String name,
    required String phone,
    required String email,
    required String password,
  }) async {
    signedIn = email.trim().toLowerCase();
    return AuthAccount(email: signedIn!);
  }

  @override
  Future<void> signOut() async => signedIn = null;
}

/// Stands in for `admin_session()`: only the super admin row is active.
class _AdminTable extends MockAdminGateway {
  _AdminTable(this.auth);

  final _FakeAuth auth;

  @override
  Future<AdminIdentity?> restore() async {
    final email = auth.signedIn;
    if (email == null || email != kSuperAdminEmail) return null;
    return AdminIdentity(email: email, role: 'super_admin');
  }
}

Future<void> _pump(
  WidgetTester tester,
  AppState state,
  Widget screen, {
  Size size = const Size(390, 844),
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    GazScope(
      state: state,
      child: MaterialApp(
        key: UniqueKey(),
        theme: AppTheme.light(),
        home: screen,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('first launch opens onboarding, then auth, then home', () async {
    expect(await resolveLaunchRoute(), LaunchRoute.onboarding);

    await OnboardingStore.markSeen();
    expect(await OnboardingStore.hasSeen(), isTrue);
    expect(await resolveLaunchRoute(), LaunchRoute.auth);

    await SessionStore.save(mode: SessionStore.guest);
    expect(await resolveLaunchRoute(), LaunchRoute.home);
  });

  testWidgets('slide one shows the artwork and its CTA opens sign up',
      (tester) async {
    final state = AppState(demoMode: true);
    await _pump(tester, state, const OnboardingScreen());

    expect(find.byKey(const ValueKey('onboarding-hero')), findsOneWidget);
    expect(find.byKey(const ValueKey('onboarding-continue')), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('onboarding-continue')));
    await tester.pumpAndSettle();

    expect(find.byType(AuthScreen), findsOneWidget);
    expect(await OnboardingStore.hasSeen(), isTrue);
  });

  testWidgets('every page is full-bleed cover art, centred', (tester) async {
    final state = AppState(demoMode: true);
    await _pump(tester, state, const OnboardingScreen());

    final page = tester.getSize(find.byType(OnboardingScreen));
    final image = tester.widget<Image>(
      find.byKey(const ValueKey('onboarding-hero')),
    );
    expect(image.fit, BoxFit.cover);
    expect(image.alignment, Alignment.center);
    expect(
      tester.getSize(find.byKey(const ValueKey('onboarding-hero'))),
      page,
    );

    // The pill painted into the art stays inside the frame, so it is tappable.
    final cta = tester.getRect(
      find.byKey(const ValueKey('onboarding-continue')),
    );
    expect(cta.top, greaterThan(0));
    expect(cta.bottom, lessThanOrEqualTo(page.height));
  });

  testWidgets('slide one fits a 360px phone without overflowing',
      (tester) async {
    final state = AppState(demoMode: true);
    await _pump(
      tester,
      state,
      const OnboardingScreen(),
      size: const Size(360, 640),
    );

    expect(find.byKey(const ValueKey('onboarding-hero')), findsOneWidget);
    expect(find.byKey(const ValueKey('onboarding-continue')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Next walks to slide three and Get started opens sign up',
      (tester) async {
    final state = AppState(demoMode: true);
    await _pump(tester, state, const OnboardingScreen());

    // Slide 2 is reached by swiping; it then owns the Next button.
    await tester.drag(
      find.byKey(const ValueKey('onboarding-carousel')),
      const Offset(-400, 0),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('onboarding-hero-2')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('onboarding-hero-3')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onboarding-get-started')));
    await tester.pumpAndSettle();

    expect(find.byType(AuthScreen), findsOneWidget);
    expect(await OnboardingStore.hasSeen(), isTrue);
  });

  testWidgets('returning user bypasses onboarding and lands on Home',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      OnboardingStore.seenKey: true,
      SessionStore.modeKey: SessionStore.guest,
    });

    expect(await resolveLaunchRoute(), LaunchRoute.home);

    final state = AppState(demoMode: true);
    await _pump(tester, state, const MainShell());
    expect(find.text('Quick Actions'), findsOneWidget);
    expect(find.byType(OnboardingScreen), findsNothing);
  });

  testWidgets('continuing as guest records the door and shows Home',
      (tester) async {
    final state = AppState(demoMode: true);
    await _pump(
      tester,
      state,
      const AuthScreen(welcomeDelay: Duration(milliseconds: 20)),
    );

    await tester.tap(find.byKey(const ValueKey('auth-guest')));
    await tester.pumpAndSettle();

    expect(find.byType(MainShell), findsOneWidget);
    expect(state.sessionMode, SessionStore.guest);
    expect(await SessionStore.mode(), SessionStore.guest);
    expect(find.text('Quick Actions'), findsOneWidget);

    // The guest id already in use keeps ordering without an account.
    state.addShopItem(state.shopItems.first);
    expect(state.cartCount, 1);
    expect(state.isSignedIn, isFalse);
  });

  testWidgets('an incomplete form is explained instead of losing the input',
      (tester) async {
    final state = AppState(demoMode: true, auth: _FakeAuth());
    await _pump(tester, state, const AuthScreen());

    await tester.enterText(find.byKey(const ValueKey('auth-name')), 'Nadege');
    await tester.enterText(
      find.byKey(const ValueKey('auth-phone')),
      '671234567',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-email')),
      'nadege@example',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-password')),
      'secret123',
    );
    await tester.tap(find.byKey(const ValueKey('auth-submit')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('auth-error')), findsOneWidget);
    expect(find.text('That email address looks incomplete.'), findsOneWidget);
    expect(find.byType(AuthScreen), findsOneWidget);
  });

  testWidgets('a refused log in shows the gateway message', (tester) async {
    final state = AppState(
      demoMode: true,
      auth: _FakeAuth(failure: AuthFailure.invalidCredentials),
    );
    await _pump(tester, state, const AuthScreen());

    await tester.tap(find.byKey(const ValueKey('auth-mode-login')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('auth-email')),
      'nadege@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-password')),
      'secret123',
    );
    await tester.tap(find.byKey(const ValueKey('auth-submit')));
    await tester.pumpAndSettle();

    expect(
      find.text('That email and password do not match an account.'),
      findsOneWidget,
    );
  });

  testWidgets('an admin email unlocks the panel after log in', (tester) async {
    final auth = _FakeAuth();
    final state = AppState(
      demoMode: true,
      auth: auth,
      admin: _AdminTable(auth),
    );
    await _pump(
      tester,
      state,
      const AuthScreen(welcomeDelay: Duration(milliseconds: 20)),
    );

    await tester.tap(find.byKey(const ValueKey('auth-mode-login')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('auth-email')),
      kSuperAdminEmail,
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-password')),
      'secret123',
    );
    await tester.tap(find.byKey(const ValueKey('auth-submit')));
    await tester.pumpAndSettle();

    expect(find.byType(MainShell), findsOneWidget);
    expect(state.isAdmin, isTrue);
    expect(state.isSuperAdmin, isTrue);
    expect(state.accountEmail, kSuperAdminEmail);
  });

  testWidgets('a customer account does not unlock the panel', (tester) async {
    final auth = _FakeAuth();
    final state = AppState(
      demoMode: true,
      auth: auth,
      admin: _AdminTable(auth),
    );
    await _pump(
      tester,
      state,
      const AuthScreen(welcomeDelay: Duration(milliseconds: 20)),
    );

    await tester.tap(find.byKey(const ValueKey('auth-mode-login')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('auth-email')),
      'nadege@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-password')),
      'secret123',
    );
    await tester.tap(find.byKey(const ValueKey('auth-submit')));
    await tester.pumpAndSettle();

    expect(state.isSignedIn, isTrue);
    expect(state.isAdmin, isFalse);
  });

  testWidgets('log out returns to sign up and forgets the session',
      (tester) async {
    final state = AppState(demoMode: true);
    await state.continueAsGuest();
    await _pump(
      tester,
      state,
      const Scaffold(body: ProfileScreen()),
      size: const Size(390, 1400),
    );

    await tester.tap(find.byKey(const ValueKey('profile-sign-out')));
    await tester.pumpAndSettle();

    expect(find.byType(AuthScreen), findsOneWidget);
    expect(state.sessionMode, isNull);
    expect(await SessionStore.mode(), isNull);
  });

  testWidgets('sign up keeps the name and phone on the device',
      (tester) async {
    final state = AppState(demoMode: true, auth: _FakeAuth());
    await _pump(
      tester,
      state,
      const AuthScreen(welcomeDelay: Duration(milliseconds: 20)),
    );

    await tester.enterText(
      find.byKey(const ValueKey('auth-name')),
      'Nadege Enow',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-phone')),
      '6 71 23 45 67',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-email')),
      'nadege@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-password')),
      'secret123',
    );
    await tester.tap(find.byKey(const ValueKey('auth-submit')));
    await tester.pumpAndSettle();

    expect(find.byType(MainShell), findsOneWidget);
    expect(state.customerName, 'Nadege Enow');
    expect(state.paymentPhone, '671234567');
    expect(state.isSignedIn, isTrue);
    expect(await SessionStore.mode(), SessionStore.account);
  });

  testWidgets('the very first screen offers the EN | FR choice',
      (tester) async {
    final state = AppState(demoMode: true);
    await _pump(tester, state, const SplashScreen());

    expect(find.text('EN'), findsOneWidget);
    expect(find.text('FR'), findsOneWidget);

    await tester.tap(find.text('FR'));
    await tester.pump();

    // The tap switches language without skipping the splash.
    expect(state.language, AppLanguage.fr);
    expect(find.byType(SplashScreen), findsOneWidget);

    // Let the splash finish so no timer outlives the test.
    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pumpAndSettle();
  });

  testWidgets('onboarding carries the EN | FR pill above the artwork',
      (tester) async {
    final state = AppState(demoMode: true);
    await _pump(tester, state, const OnboardingScreen());

    expect(find.text('Skip'), findsOneWidget);

    await tester.tap(find.text('FR'));
    await tester.pumpAndSettle();

    expect(state.language, AppLanguage.fr);
    expect(find.text('Passer'), findsOneWidget);
  });

  testWidgets('the pill translates the sign-up form before an account exists',
      (tester) async {
    final state = AppState(demoMode: true);
    await _pump(tester, state, const AuthScreen());

    expect(find.text('Create your account'), findsOneWidget);

    await tester.tap(find.text('FR'));
    await tester.pumpAndSettle();

    expect(find.text('Créez votre compte'), findsOneWidget);
    expect(find.text('Inscription'), findsOneWidget);
    expect(find.text('Créer le compte'), findsOneWidget);
    expect(state.language, AppLanguage.fr);
  });
}
