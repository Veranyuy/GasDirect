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

  /// Name and phone stored with the account. Gateways without profile access
  /// return [AccountProfile.empty], which leaves a form untouched.
  Future<AccountProfile> accountProfile() async => AccountProfile.empty;

  /// Stores the marketplace city on the account, so a second phone opens the
  /// same city. Gateways without profile access simply keep the local choice.
  Future<void> savePreferredCity(String city) async {}
}

class SupabaseAuthGateway implements AuthGateway {
  SupabaseAuthGateway({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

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

/// Used when Supabase never initialised: accounts stay closed, guests still
/// order.
class OfflineAuthGateway implements AuthGateway {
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
