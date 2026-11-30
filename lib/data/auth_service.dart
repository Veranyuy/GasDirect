import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Why a sign-up or log-in was refused, mapped to something the UI can explain.
enum AuthFailure {
  invalidCredentials,
  emailInUse,
  weakPassword,
  emailNotConfirmed,
  rateLimited,
  offline,

  /// Accounts are not configured in this build (Supabase never initialised).
  unavailable,
  unknown,
}

class AuthFailureException implements Exception {
  const AuthFailureException(this.failure);

  final AuthFailure failure;

  @override
  String toString() => 'AuthFailureException($failure)';
}

/// Why the database kept an account instead of deleting it, or why the request
/// never reached it.
enum AccountDeletionFailure {
  /// A delivery is still on the road, so dispatch must keep the order.
  activeDelivery,

  /// The account owns a depot or rider profile, or is on the admin team.
  linkedAccount,

  /// The session expired before the request.
  notSignedIn,

  /// Accounts are not configured, or the link is down.
  unavailable,

  unknown,
}

class AccountDeletionException implements Exception {
  const AccountDeletionException(this.failure);

  final AccountDeletionFailure failure;

  @override
  String toString() => 'AccountDeletionException($failure)';
}

/// A signed-in account, or a fresh sign-up that still has to confirm its email.
class AuthAccount {
  const AuthAccount({
    required this.email,
    this.emailConfirmationPending = false,
  });

  final String email;

  /// True when Supabase created the user but returned no session, because the
  /// project asks for an email confirmation first.
  final bool emailConfirmationPending;
}

/// What the signed-in account already knows about its owner, so a form can
/// start from it instead of asking again. Empty fields mean "not on file".
class AccountProfile {
  const AccountProfile({this.name = '', this.phone = ''});

  final String name;
  final String phone;

  static const AccountProfile empty = AccountProfile();
}

/// Account boundary for customers. Guests never touch it.
abstract class AuthGateway {
  const AuthGateway();

  /// Throws [AuthFailureException] when the pair is refused.
  Future<AuthAccount> signIn({
    required String email,
    required String password,
  });

  /// Creates the account; name and phone also travel in the user metadata.
  Future<AuthAccount> signUp({
    required String name,
    required String phone,
    required String email,
    required String password,
  });

  Future<void> signOut();

  /// Deletes the signed-in customer's account and its data. Gateways without
  /// accounts refuse with [AccountDeletionFailure.unavailable].
  Future<void> deleteAccount() async =>
      throw const AccountDeletionException(AccountDeletionFailure.unavailable);

  /// Name and phone stored with the account. Gateways without profile access
  /// return [AccountProfile.empty], which leaves a form untouched.
  Future<AccountProfile> accountProfile() async => AccountProfile.empty;

  /// Stores the marketplace city on the account, so a second phone opens the
  /// same city. Gateways without profile access simply keep the local choice.
  Future<void> savePreferredCity(String city) async {}

  /// Emails a reset link. [redirectTo] is where the link returns (the web
  /// build's own URL). Gateways without email cannot honour it.
  Future<void> sendPasswordReset(String email, {String? redirectTo}) async {}

  /// Emits when a recovery link has signed the account in and a new password
  /// must be chosen. Empty for gateways that cannot receive deep links.
  Stream<void> get passwordRecovery => const Stream<void>.empty();

  /// Replaces the password of the session the recovery link opened.
  Future<void> updatePassword(String newPassword) async {}

  /// Email of the account the recovery link signed in, or null.
  Future<String?> sessionEmail() async => null;

  /// True when a recovery link opened the app before a screen was listening.
  /// Reading it clears the flag; gateways without deep links answer false.
  bool takePendingRecovery() => false;
}

class SupabaseAuthGateway implements AuthGateway {
  SupabaseAuthGateway({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client {
    // Listen immediately: the link that launched the app is exchanged as soon
    // as Supabase.initialize completes, which can be before the first screen
    // exists. [_RecoverySignal] holds that event until someone listens.
    _client.auth.onAuthStateChange.listen(
      (state) {
        if (state.event == AuthChangeEvent.passwordRecovery) _recovery.mark();
      },
      onError: (Object error) =>
          debugPrint('GazDirect: auth state stream failed ($error)'),
    );
  }

  final SupabaseClient _client;

  final _RecoverySignal _recovery = _RecoverySignal();

  @override
  Future<AuthAccount> signIn({
    required String email,
    required String password,
  }) async {
    final address = email.trim().toLowerCase();
    try {
      final response = await _client.auth.signInWithPassword(
        email: address,
        password: password,
      );
      return AuthAccount(email: response.user?.email ?? address);
    } catch (error) {
      debugPrint('GazDirect: sign-in failed ($error)');
      throw AuthFailureException(_map(error));
    }
  }

  @override
  Future<AuthAccount> signUp({
    required String name,
    required String phone,
    required String email,
    required String password,
  }) async {
    final address = email.trim().toLowerCase();
    try {
      final response = await _client.auth.signUp(
        email: address,
        password: password,
        data: {
          'full_name': name.trim(),
          'phone': phone.trim(),
        },
      );
      return AuthAccount(
        email: response.user?.email ?? address,
        // A project with email confirmation on returns no session here.
        emailConfirmationPending: response.session == null,
      );
    } catch (error) {
      debugPrint('GazDirect: sign-up failed ($error)');
      throw AuthFailureException(_map(error));
    }
  }

  @override
  Future<AccountProfile> accountProfile() async {
    try {
      final data = _client.auth.currentUser?.userMetadata;
      final name = _metadata(data, 'full_name');
      return AccountProfile(
        name: name.isNotEmpty ? name : _metadata(data, 'name'),
        phone: _metadata(data, 'phone'),
      );
    } catch (error) {
      debugPrint('GazDirect: account profile unavailable ($error)');
      return AccountProfile.empty;
    }
  }

  static String _metadata(Map<String, dynamic>? data, String key) {
    final value = data?[key];
    return value is String ? value.trim() : '';
  }

  @override
  Future<void> savePreferredCity(String city) async {
    if (_client.auth.currentUser == null || city.trim().isEmpty) return;
    try {
      await _client.auth.updateUser(
        UserAttributes(data: {'city': city.trim()}),
      );
    } catch (error) {
      debugPrint('GazDirect: preferred city not saved ($error)');
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _client.auth.signOut();
    } catch (error) {
      debugPrint('GazDirect: sign-out failed ($error)');
    }
  }

  @override
  Future<void> deleteAccount() async {
    try {
      await _client.rpc('delete_my_account');
    } catch (error) {
      debugPrint('GazDirect: account deletion failed ($error)');
      throw AccountDeletionException(_deletionFailure(error));
    }
    // The user no longer exists, so asking the server to end the session could
    // only fail; clear what this device holds before the caller signs out.
    try {
      await _client.auth.signOut(scope: SignOutScope.local);
    } catch (error) {
      debugPrint('GazDirect: deleted account session not cleared ($error)');
    }
  }

  /// The SQLSTATEs `delete_my_account()` raises, plus the two transport cases.
  static AccountDeletionFailure _deletionFailure(Object error) {
    if (error is TimeoutException || error is SocketException) {
      return AccountDeletionFailure.unavailable;
    }
    if (error is PostgrestException) {
      return switch (error.code) {
        '22000' => AccountDeletionFailure.activeDelivery,
        '55000' => AccountDeletionFailure.linkedAccount,
        '42501' => AccountDeletionFailure.notSignedIn,
        _ => AccountDeletionFailure.unknown,
      };
    }
    return AccountDeletionFailure.unknown;
  }

  @override
  Stream<void> get passwordRecovery => _recovery.stream;

  @override
  bool takePendingRecovery() => _recovery.take();

  @override
  Future<void> sendPasswordReset(String email, {String? redirectTo}) async {
    try {
      await _client.auth.resetPasswordForEmail(
        email.trim().toLowerCase(),
        redirectTo: redirectTo,
      );
    } catch (error) {
      debugPrint('GazDirect: password reset email failed ($error)');
      throw AuthFailureException(_map(error));
    }
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    try {
      await _client.auth.updateUser(UserAttributes(password: newPassword));
    } catch (error) {
      debugPrint('GazDirect: password update failed ($error)');
      throw AuthFailureException(_map(error));
    }
  }

  @override
  Future<String?> sessionEmail() async => _client.auth.currentUser?.email;

  static AuthFailure _map(Object error) {
    if (error is AuthFailureException) return error.failure;
    if (error is TimeoutException || error is SocketException) {
      return AuthFailure.offline;
    }
    if (error is AuthException) {
      final code = (error.code ?? '').toLowerCase();
      if (code.contains('invalid_credentials') ||
          code.contains('invalid_grant')) {
        return AuthFailure.invalidCredentials;
      }
      if (code.contains('email_not_confirmed')) {
        return AuthFailure.emailNotConfirmed;
      }
      if (code.contains('user_already_exists') ||
          code.contains('email_exists')) {
        return AuthFailure.emailInUse;
      }
      if (code.contains('weak_password')) return AuthFailure.weakPassword;
      if (code.contains('rate_limit') || code.contains('too_many')) {
        return AuthFailure.rateLimited;
      }
      if (error.message.toLowerCase().contains('already registered')) {
        return AuthFailure.emailInUse;
      }
      // A dead link surfaces as a socket error inside the request.
      if (error.statusCode == '0') return AuthFailure.offline;
      return AuthFailure.unknown;
    }
    return AuthFailure.unknown;
  }
}

/// Scheme the app answers on (registered in `AndroidManifest.xml` and
/// `Info.plist`), and the exact redirect both phone platforms ask Supabase
/// for. The same URL must be on the project's redirect allow list.
const String kRecoveryUrlScheme = 'com.gazdirect.gazdirect';
const String kMobilePasswordResetRedirect =
    '$kRecoveryUrlScheme://reset-password';

/// Where a reset email should return: the running web build in a browser,
/// the app's own scheme on phones. Desktop builds leave it to the Site URL.
String? passwordResetRedirect() {
  if (kIsWeb) return Uri.base.removeFragment().toString();
  if (defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS) {
    return kMobilePasswordResetRedirect;
  }
  return null;
}

/// Keeps a recovery event that arrives before the app listens, so the link
/// that launched the app still opens the set-password screen.
class _RecoverySignal {
  final StreamController<void> _events = StreamController<void>.broadcast();
  bool _unheard = false;

  Stream<void> get stream => _events.stream;

  void mark() {
    if (_events.hasListener) {
      _events.add(null);
    } else {
      _unheard = true;
    }
  }

  bool take() {
    if (!_unheard) return false;
    _unheard = false;
    return true;
  }
}

/// Used when Supabase never initialised: accounts stay closed, guests still
/// order.
class OfflineAuthGateway extends AuthGateway {
  const OfflineAuthGateway();

  @override
  Future<AuthAccount> signIn({
    required String email,
    required String password,
  }) async =>
      throw const AuthFailureException(AuthFailure.unavailable);

  @override
  Future<AuthAccount> signUp({
    required String name,
    required String phone,
    required String email,
    required String password,
  }) async =>
      throw const AuthFailureException(AuthFailure.unavailable);

  @override
  Future<AccountProfile> accountProfile() async => AccountProfile.empty;

  @override
  Future<void> savePreferredCity(String city) async {}

  @override
  Future<void> signOut() async {}
}
