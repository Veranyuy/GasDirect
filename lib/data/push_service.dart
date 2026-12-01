import 'dart:async';

import 'package:flutter/foundation.dart';

/// Where a notification tap should take the customer.
///
/// `refill` is the refill nudge, which opens checkout for the last cylinder
/// instead of a delivery that does not exist yet.
class PushTap {
  const PushTap({this.orderId, this.refill = false});

  final String? orderId;
  final bool refill;
}

/// The push channel the app talks to.
///
/// The app never imports Firebase directly: [DisabledPushGateway] is what a
/// build without native config (or without the packages' platform support)
/// gets, so everything above this boundary keeps working untouched.
abstract class PushGateway {
  /// True once a messaging client is available and can produce a token.
  bool get isReady;

  /// Notification taps, already resolved to the order or the refill nudge.
  Stream<PushTap> get taps;

  /// Asks for permission once, then registers this device. Called at the
  /// moments a customer expects it: after an order, after opting into refill
  /// reminders.
  Future<void> ensureRegistered({required String locale});

  /// Re-writes the token with the current locale, and again after a sign-in or
  /// sign-out so the row belongs to the right identity.
  Future<void> sync({required String locale, bool force = false});

  Future<void> dispose();
}

/// A build with no Firebase configuration: every call is a no-op and the app
/// behaves exactly as it did before push existed.
class DisabledPushGateway implements PushGateway {
  const DisabledPushGateway();

  @override
  bool get isReady => false;

  @override
  Stream<PushTap> get taps => const Stream<PushTap>.empty();

  @override
  Future<void> ensureRegistered({required String locale}) async {}

  @override
  Future<void> sync({required String locale, bool force = false}) async {}

  @override
  Future<void> dispose() async {}
}

/// Writes this device's FCM token to `device_push_tokens`.
abstract class PushTokenGateway {
  /// Registers or refreshes the token. RLS derives the owner from the session
  /// (or the `x-guest-id` header), so the payload never names an account.
  Future<void> save({
    required String token,
    required String platform,
    required String locale,
  });

  /// Removes the token when the customer turns notifications off.
  Future<void> remove(String token);
}

/// Used when Supabase itself never initialised.
class DisabledPushTokenGateway implements PushTokenGateway {
  const DisabledPushTokenGateway();

  @override
  Future<void> save({
    required String token,
    required String platform,
    required String locale,
  }) async {}

  @override
  Future<void> remove(String token) async {}
}

/// Keeps `device_push_tokens` in step with the device: one write when the
/// token is first seen, another when FCM rotates it or the language changes,
/// and none when nothing moved.
class PushTokenSync {
  PushTokenSync({
    required this.gateway,
    required this.readToken,
    required this.platform,
  });

  final PushTokenGateway gateway;

  /// Null means "this build cannot ask FCM for a token" (no VAPID key on web,
  /// no native config), which is a silent no-op rather than an error.
  final Future<String?> Function() readToken;
  final String platform;

  String? _token;
  String? _locale;

  /// The token last written, for removal when notifications are turned off.
  String? get registeredToken => _token;

  /// True when the device now has a token registered for [locale].
  Future<bool> sync(String locale) async {
    String? value;
    try {
      value = (await readToken())?.trim();
    } catch (error) {
      debugPrint('GazDirect: push token unavailable ($error)');
      return false;
    }
    if (value == null || value.isEmpty) return false;
    if (value == _token && locale == _locale) return true;

    try {
      await gateway.save(token: value, platform: platform, locale: locale);
    } catch (error) {
      debugPrint('GazDirect: push token not saved ($error)');
      return false;
    }
    _token = value;
    _locale = locale;
    return true;
  }

  /// A new identity (sign-in, sign-out) must own the same token next time.
  void forget() {
    _token = null;
    _locale = null;
  }
}

/// The `platform` column value for this build.
String pushPlatformName() {
  if (kIsWeb) return 'web';
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => 'android',
    TargetPlatform.iOS => 'ios',
    _ => 'web',
  };
}
