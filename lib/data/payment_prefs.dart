import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers the last mobile money number so checkout can pre-fill it.
class PaymentPrefs {
  const PaymentPrefs._();

  static const String storageKey = 'gazdirect.payment_phone';

  static Future<String> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(storageKey) ?? '';
    } catch (error) {
      debugPrint('GazDirect: payment phone not loaded ($error)');
      return '';
    }
  }

  /// Forgets the number, e.g. when the account it belonged to is deleted.
  static Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(storageKey);
    } catch (error) {
      debugPrint('GazDirect: payment phone not cleared ($error)');
    }
  }

  static Future<void> save(String phone) async {
    if (phone.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, phone);
    } catch (error) {
      debugPrint('GazDirect: payment phone not saved ($error)');
    }
  }
}
