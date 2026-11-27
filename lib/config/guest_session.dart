import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Opaque per-install guest identifier.
///
/// Supabase has anonymous sign-ins disabled, so guest orders are scoped with a
/// generated id sent as `x-guest-id` and enforced by the `orders` RLS policies.
class GuestSession {
  const GuestSession._();

  static const String storageKey = 'gazdirect.guest_id';
  static const String headerName = 'x-guest-id';

  static String? _cached;

  /// The id used by this session; available after [loadOrCreateId].
  static String? get currentId => _cached;

  static Future<String> loadOrCreateId() async {
    final cached = _cached;
    if (cached != null) return cached;

    try {
      final prefs = await SharedPreferences.getInstance();
      final existing = prefs.getString(storageKey);
      if (existing != null && existing.isNotEmpty) {
        return _cached = existing;
      }
      final created = _randomId();
      await prefs.setString(storageKey, created);
      return _cached = created;
    } catch (error) {
      // Private browsing / storage disabled: keep a session-only id.
      debugPrint('GazDirect: guest id not persisted ($error)');
      return _cached = _randomId();
    }
  }

  static String _randomId() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }
}
