import 'package:shared_preferences/shared_preferences.dart';

import '../models/distributor.dart';

/// The city the customer last browsed, kept on this device so the marketplace
/// opens where they left off. Signed-in customers also have it written to their
/// account metadata; this local copy is what a guest gets.
class CityPrefs {
  const CityPrefs._();

  static const String _key = 'gazdirect.city';

  static Future<String?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = prefs.getString(_key);
      if (value == null || value.trim().isEmpty) return null;
      return normalizeCity(value);
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(String city) async {
    final next = normalizeCity(city);
    if (next.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, next);
    } catch (_) {
      // A device without storage still keeps the choice for this session.
    }
  }
}
