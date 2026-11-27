import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/usage_survey.dart';

/// Local home for the opt-in gas survey. Nothing is sent to the server: the
/// gauge is a private estimate, and clearing the survey removes every trace.
class UsageSurveyStore {
  const UsageSurveyStore._();

  static const String storageKey = 'gazdirect.usage_survey';
  static const String skippedKey = 'gazdirect.usage_survey_skipped';

  static Future<UsageSurvey?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return UsageSurvey.fromJson(decoded);
    } catch (error) {
      debugPrint('GazDirect: usage survey not restored ($error)');
      return null;
    }
  }

  static Future<void> save(UsageSurvey survey) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, jsonEncode(survey.toJson()));
    } catch (error) {
      debugPrint('GazDirect: usage survey not saved ($error)');
    }
  }

  static Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(storageKey);
    } catch (error) {
      debugPrint('GazDirect: usage survey not cleared ($error)');
    }
  }

  /// True once the customer has skipped or switched the survey off, so the
  /// first-launch prompt never nags them again.
  static Future<bool> loadSkipped() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(skippedKey) ?? false;
    } catch (error) {
      debugPrint('GazDirect: skip flag not restored ($error)');
      return false;
    }
  }

  static Future<void> saveSkipped() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(skippedKey, true);
    } catch (error) {
      debugPrint('GazDirect: skip flag not saved ($error)');
    }
  }

  static Future<void> clearSkipped() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(skippedKey);
    } catch (error) {
      debugPrint('GazDirect: skip flag not cleared ($error)');
    }
  }
}
