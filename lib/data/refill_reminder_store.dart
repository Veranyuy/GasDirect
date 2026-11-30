import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers which day the customer put the refill nudge away, so it comes
/// back the next day instead of on every rebuild.
class RefillReminderStore {
  const RefillReminderStore._();

  static const String storageKey = 'gazdirect.refill_reminder_dismissed_on';

  /// Calendar day key; the estimate itself can move during the day.
  static String dayKey(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';

  static Future<String?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(storageKey);
    } catch (error) {
      debugPrint('GazDirect: refill reminder state not read ($error)');
      return null;
    }
  }

  static Future<void> save(DateTime day) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, dayKey(day));
    } catch (error) {
      debugPrint('GazDirect: refill reminder state not saved ($error)');
    }
  }

  static Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(storageKey);
    } catch (error) {
      debugPrint('GazDirect: refill reminder state not cleared ($error)');
    }
  }
}
