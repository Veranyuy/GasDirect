import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/auth_service.dart';
import 'package:gazdirect/main.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/screens/auth_screen.dart';
import 'package:gazdirect/screens/reset_password_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Records the reset mail and the password the app sends.
class _RecoveryAuth extends AuthGateway {
  String? resetEmail;
  String? redirect;
  String? savedPassword;

  @override
  Future<void> sendPasswordReset(String email, {String? redirectTo}) async {
    resetEmail = email;
    redirect = redirectTo;
  }

  @override
  Stream<void> get passwordRecovery => const Stream<void>.empty();

  @override
  Future<void> updatePassword(String newPassword) async {
    savedPassword = newPassword;
  }

  @override
  Future<String?> sessionEmail() async => 'ada@example.com';

  @override
  Future<AccountProfile> accountProfile() async => AccountProfile.empty;

  @override
  Future<void> savePreferredCity(String city) async {}

  @override
  Future<AuthAccount> signIn({
    required String email,
    required String password,
  }) async =>
      AuthAccount(email: email.trim().toLowerCase());

  @override
  Future<AuthAccount> signUp({
    required String name,
    required String phone,
    required String email,
    required String password,
  }) async =>
      AuthAccount(email: email.trim().toLowerCase());

  @override
  Future<void> signOut() async {}
}

/// The link was exchanged before the first screen existed.
class _PendingRecoveryAuth extends _RecoveryAuth {
  @override
  bool takePendingRecovery() => true;
}

/// Emits recovery events on demand, as a deep link would at runtime.
class _LiveRecoveryAuth extends _RecoveryAuth {
  final StreamController<void> _events = StreamController<void>.broadcast();

  @override
  Stream<void> get passwordRecovery => _events.stream;

  void emit() => _events.add(null);

  Future<void> close() => _events.close();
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

  testWidgets('the log-in door offers a reset link and emails it',
      (tester) async {
    final auth = _RecoveryAuth();
    final state = AppState(demoMode: true, auth: auth);
    await _pump(tester, state, const AuthScreen());

    await tester.tap(find.byKey(const ValueKey('auth-mode-login')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('auth-forgot-password')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('auth-email')),
      'ada@example.com',
    );
    await tester.tap(find.byKey(const ValueKey('auth-forgot-password')));
    await tester.pumpAndSettle();

    expect(find.text('Reset your password'), findsOneWidget);
    // The email typed on the form travels into the dialog.
    final resetField = tester.widget<TextField>(
      find.byKey(const ValueKey('reset-email')),
    );
    expect(resetField.controller?.text, 'ada@example.com');

    await tester.tap(find.byKey(const ValueKey('reset-send')));
    await tester.pumpAndSettle();

    expect(auth.resetEmail, 'ada@example.com');
    expect(find.text('Check your inbox for the reset link.'), findsOneWidget);
  });

  testWidgets('a new password must be confirmed before it is saved',
      (tester) async {
    final auth = _RecoveryAuth();
    final state = AppState(demoMode: true, auth: auth);
    await _pump(tester, state, const ResetPasswordScreen());

    await tester.enterText(
      find.byKey(const ValueKey('reset-password-new')),
      'lantern1',
    );
    await tester.enterText(
      find.byKey(const ValueKey('reset-password-confirm')),
      'lantern2',
    );
    await tester.tap(find.byKey(const ValueKey('reset-password-submit')));
    await tester.pumpAndSettle();

    expect(find.text('The two passwords do not match.'), findsOneWidget);
    expect(auth.savedPassword, isNull);

    await tester.enterText(
      find.byKey(const ValueKey('reset-password-confirm')),
      'lantern1',
    );
    await tester.tap(find.byKey(const ValueKey('reset-password-submit')));
    await tester.pumpAndSettle();

    expect(auth.savedPassword, 'lantern1');
    expect(state.isSignedIn, isTrue);
    expect(state.accountEmail, 'ada@example.com');
    expect(find.byKey(const ValueKey('reset-password-done')), findsOneWidget);
  });

  test('phones return the reset link through the app scheme', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    expect(
      passwordResetRedirect(),
      'com.gazdirect.gazdirect://reset-password',
    );
  });

  testWidgets('a link that opened the app lands on the new password form',
      (tester) async {
    await tester.pumpWidget(GazDirectApp(auth: _PendingRecoveryAuth()));
    await tester.pumpAndSettle();

    expect(find.byType(ResetPasswordScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('reset-password-new')), findsOneWidget);
  });

  testWidgets('a recovery link opens the form over the running app',
      (tester) async {
    final auth = _LiveRecoveryAuth();
    addTearDown(auth.close);

    await tester.pumpWidget(GazDirectApp(auth: auth));
    await tester.pump();

    auth.emit();
    await tester.pumpAndSettle();

    expect(find.byType(ResetPasswordScreen), findsOneWidget);

    // The splash timer still fires; it must leave the recovery screen alone.
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.byType(ResetPasswordScreen), findsOneWidget);
  });

  testWidgets('the reset screen is bilingual', (tester) async {
    final auth = _RecoveryAuth();
    final state = AppState(demoMode: true, auth: auth)
      ..setLanguage(AppLanguage.fr);
    await _pump(tester, state, const ResetPasswordScreen());

    expect(find.text('Choisissez un nouveau mot de passe'), findsOneWidget);
    expect(find.text('Confirmez le mot de passe'), findsOneWidget);
  });
}
