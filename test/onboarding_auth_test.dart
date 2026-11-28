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
  Future<AccountProfile> accountProfile() async => AccountProfile.empty;

  @override
  Future<void> savePreferredCity(String city) async {}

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

/// The asset painted by the melt strip filed under [key].
String _meltAsset(WidgetTester tester, String key) {
  final strip = tester.widget<Image>(
    find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byType(Image),
    ),
  );
  return (strip.image as AssetImage).assetName;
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

  testWidgets('the artwork is contained, never cropped, on a 360px phone',
      (tester) async {
    final state = AppState(demoMode: true);
    await _pump(
      tester,
      state,
      const OnboardingScreen(),
      size: const Size(360, 800),
    );

    final page = tester.getRect(find.byType(OnboardingScreen));
    final image = tester.widget<Image>(
      find.byKey(const ValueKey('onboarding-hero')),
    );
    expect(image.fit, BoxFit.contain);
    expect(image.alignment, Alignment.center);

    // Full width of the 768x1376 plate: 360 wide, 645 tall, centred, with
    // charcoal above and below instead of cropped sides.
    final art = tester.getRect(find.byKey(const ValueKey('onboarding-hero')));
    expect(art.width, closeTo(page.width, 0.5));
    expect(art.height, closeTo(page.width * 1376 / 768, 0.5));
    expect(art.center.dx, closeTo(page.center.dx, 0.5));

    // The invisible CTA sits exactly on the pill painted into the picture.
    final cta = tester.getRect(
      find.byKey(const ValueKey('onboarding-continue')),
    );
    expect(cta.left, closeTo(art.left + 0.0625 * art.width, 0.5));
    expect(cta.right, closeTo(art.left + 0.9375 * art.width, 0.5));
    expect(cta.top, closeTo(art.top + 0.8866 * art.height, 0.5));
    expect(cta.bottom, closeTo(art.top + 0.9535 * art.height, 0.5));
  });

  testWidgets('the tall slides also keep their full width on a 360px phone',
      (tester) async {
    final state = AppState(demoMode: true);
    await _pump(
      tester,
      state,
      const OnboardingScreen(),
      size: const Size(360, 800),
    );

    await tester.drag(
      find.byKey(const ValueKey('onboarding-carousel')),
      const Offset(-400, 0),
    );
    await tester.pumpAndSettle();

    final art = tester.getRect(find.byKey(const ValueKey('onboarding-hero-2')));
    expect(art.width, closeTo(360, 0.5));
    expect(art.height, closeTo(360 * 1306 / 768, 0.5));
    expect(art.left, closeTo(0, 0.5));

    final cta = tester.getRect(find.byKey(const ValueKey('onboarding-next')));
    expect(cta.top, closeTo(art.top + 0.88 * art.height, 0.5));
    expect(cta.bottom, closeTo(art.top + 0.9487 * art.height, 0.5));
    expect(cta.bottom, lessThanOrEqualTo(800));
    expect(tester.takeException(), isNull);
  });

  testWidgets('each slide melts its own artwork edge into the page',
      (tester) async {
    final state = AppState(demoMode: true);
    await _pump(
      tester,
      state,
      const OnboardingScreen(),
      size: const Size(360, 800),
    );

    final art = tester.getRect(find.byKey(const ValueKey('onboarding-hero')));
    final above = tester.getRect(
      find.byKey(const ValueKey('onboarding-hero-melt-top')),
    );
    final below = tester.getRect(
      find.byKey(const ValueKey('onboarding-hero-melt-bottom')),
    );

    // Each band runs from the picture's edge to the page edge, so the
    // artwork's own row sits right on the seam with no gap and no flat line.
    expect(above.top, closeTo(0, 0.5));
    expect(above.bottom, closeTo(art.top, 0.5));
    expect(below.top, closeTo(art.bottom, 0.5));
    expect(below.bottom, closeTo(800, 0.5));
    expect(above.width, closeTo(art.width, 0.5));

    // Nothing beside the picture on a phone: it already spans the width.
    expect(
      find.byKey(const ValueKey('onboarding-hero-melt-left')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('onboarding-hero-melt-right')),
      findsNothing,
    );
    expect(below.left, closeTo(art.left, 0.5));

    // Slide one's lighter #2D3338 top and #2E3137 bottom come from the same
    // picture stretched over the band, not from a constant behind it.
    expect(_meltAsset(tester, 'onboarding-hero-melt-top'), kOnboardingHeroAsset);
    expect(
      _meltAsset(tester, 'onboarding-hero-melt-bottom'),
      kOnboardingHeroAsset,
    );
    final stretched = tester.getRect(
      find.descendant(
        of: find.byKey(const ValueKey('onboarding-hero-melt-top')),
        matching: find.byType(Image),
      ),
    );
    expect(stretched.height, greaterThan(above.height));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a wide window melts the artwork out of both side bands',
      (tester) async {
    final state = AppState(demoMode: true);
    await _pump(
      tester,
      state,
      const OnboardingScreen(),
      size: const Size(1200, 800),
    );

    // Height is the short axis here, so the 768x1376 plate is full height and
    // centred with room on either side instead of being cropped to fill.
    final art = tester.getRect(find.byKey(const ValueKey('onboarding-hero')));
    expect(art.height, closeTo(800, 0.5));
    expect(art.width, closeTo(800 * 768 / 1376, 0.5));
    expect(art.center.dx, closeTo(600, 0.5));

    // Nothing above or below to melt, and both sides carry the picture out to
    // the screen edge, so no hard vertical line is left at the frame.
    expect(
      find.byKey(const ValueKey('onboarding-hero-melt-top')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('onboarding-hero-melt-bottom')),
      findsNothing,
    );
    final left = tester.getRect(
      find.byKey(const ValueKey('onboarding-hero-melt-left')),
    );
    final right = tester.getRect(
      find.byKey(const ValueKey('onboarding-hero-melt-right')),
    );
    expect(left.left, closeTo(0, 0.5));
    expect(left.right, closeTo(art.left, 0.5));
    expect(left.top, closeTo(art.top, 0.5));
    expect(left.bottom, closeTo(art.bottom, 0.5));
    expect(right.left, closeTo(art.right, 0.5));
    expect(right.right, closeTo(1200, 0.5));
    expect(
      _meltAsset(tester, 'onboarding-hero-melt-left'),
      kOnboardingHeroAsset,
    );
    expect(
      _meltAsset(tester, 'onboarding-hero-melt-right'),
      kOnboardingHeroAsset,
    );

    // Slide one's left rim is stretched across the band, not scaled with it.
    final strip = tester.getRect(
      find.descendant(
        of: find.byKey(const ValueKey('onboarding-hero-melt-left')),
        matching: find.byType(Image),
      ),
    );
    expect(strip.width, greaterThan(left.width));
    expect(strip.height, closeTo(art.height, 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the tall slides melt sideways on their own artwork',
      (tester) async {
    final state = AppState(demoMode: true);
    await _pump(
      tester,
      state,
      const OnboardingScreen(),
      size: const Size(1200, 800),
    );

    await tester.drag(
      find.byKey(const ValueKey('onboarding-carousel')),
      const Offset(-600, 0),
    );
    await tester.pumpAndSettle();

    final art = tester.getRect(
      find.byKey(const ValueKey('onboarding-hero-2')),
    );
    final left = tester.getRect(
      find.byKey(const ValueKey('onboarding-hero-2-melt-left')),
    );
    final right = tester.getRect(
      find.byKey(const ValueKey('onboarding-hero-2-melt-right')),
    );
    expect(left.right, closeTo(art.left, 0.5));
    expect(left.left, closeTo(0, 0.5));
    expect(right.left, closeTo(art.right, 0.5));
    expect(right.right, closeTo(1200, 0.5));
    expect(
      _meltAsset(tester, 'onboarding-hero-2-melt-left'),
      kOnboardingSwapAsset,
    );
    expect(
      _meltAsset(tester, 'onboarding-hero-2-melt-right'),
      kOnboardingSwapAsset,
    );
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
