import 'package:shared_preferences/shared_preferences.dart';

/// The name shown on the profile tab. The phone reuses [PaymentPrefs] so a
/// number typed on either screen pre-fills checkout.
class CustomerProfile {
  const CustomerProfile._();

  static const String nameKey = 'gazdirect.customer_name';

  static Future<String> loadName() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getString(nameKey) ?? '').trim();
    } catch (_) {
      // Widget tests and a first-run platform hiccup have no store yet.
      return '';
    }
  }

  static Future<void> saveName(String name) async {
    final prefs = await SharedPreferences.getInstance();
    final value = name.trim();
    if (value.isEmpty) {
      await prefs.remove(nameKey);
    } else {
      await prefs.setString(nameKey, value);
    }
  }
}
