import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gaz_strings.dart';

/// Records the customer's EN | FR pill choice.
///
/// English is the language GazDirect opens in. A choice made with the pill
/// applies for the running session only, so an earlier "FR" tap never makes
/// the next launch start in French.
class LanguageStore {
  const LanguageStore._();

  static const String storageKey = 'gazdirect.language';

  /// Always English, whatever the previous session stored.
  static Future<AppLanguage> load() async => AppLanguage.en;

  static Future<void> save(AppLanguage language) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, language.code);
    } catch (error) {
      debugPrint('GazDirect: language not saved ($error)');
    }
  }
}
