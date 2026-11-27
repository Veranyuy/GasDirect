import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gaz_strings.dart';

/// Persists the customer's EN | FR choice.
class LanguageStore {
  const LanguageStore._();

  static const String storageKey = 'gazdirect.language';

  static Future<AppLanguage> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return AppLanguage.fromCode(prefs.getString(storageKey));
    } catch (error) {
      debugPrint('GazDirect: language not restored ($error)');
      return AppLanguage.en;
    }
  }

  static Future<void> save(AppLanguage language) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, language.code);
    } catch (error) {
      debugPrint('GazDirect: language not saved ($error)');
    }
  }
}
