import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'push_service.dart';

/// Stores this device's token through the `device_push_tokens` policies.
///
/// The client sends only the token, its platform and the app language. The
/// owner column is derived in the database from the signed-in session or the
/// install's `x-guest-id`, so a tampered payload cannot register a token for
/// someone else.
class SupabasePushTokenGateway implements PushTokenGateway {
  SupabasePushTokenGateway({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  @override
  Future<void> save({
    required String token,
    required String platform,
    required String locale,
  }) async {
    try {
      await _client.from('device_push_tokens').upsert({
        'token': token.trim(),
        'platform': platform,
        'locale': locale,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'token');
    } catch (error) {
      // A push token is a nice-to-have: a failed write never blocks the app.
      debugPrint('GazDirect: push token not registered ($error)');
    }
  }

  @override
  Future<void> remove(String token) async {
    try {
      await _client.from('device_push_tokens').delete().eq('token', token);
    } catch (error) {
      debugPrint('GazDirect: push token not removed ($error)');
    }
  }
}
