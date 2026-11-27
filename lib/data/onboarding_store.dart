import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// First-launch carousel flag.
class OnboardingStore {
  const OnboardingStore._();

  /// Written once the customer finishes, skips or signs up from the carousel.
  static const String seenKey = 'has_seen_onboarding';

  static Future<bool> hasSeen() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(seenKey) ?? false;
    } catch (error) {
      debugPrint('GazDirect: onboarding flag not read ($error)');
      return false;
    }
  }

  static Future<void> markSeen() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(seenKey, true);
    } catch (error) {
      debugPrint('GazDirect: onboarding flag not saved ($error)');
    }
  }

  static Future<void> reset() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(seenKey);
    } catch (error) {
      debugPrint('GazDirect: onboarding flag not cleared ($error)');
    }
  }
}

/// Which door the customer walked through on this install: a guest session or
/// a real account. Guest ordering keeps working with or without one.
class SessionStore {
  const SessionStore._();

  static const String modeKey = 'gazdirect.session_mode';
  static const String emailKey = 'gazdirect.session_email';

  static const String guest = 'guest';
  static const String account = 'account';

  static Future<String?> mode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(modeKey);
    } catch (error) {
      debugPrint('GazDirect: session mode not read ($error)');
      return null;
    }
  }

  static Future<String?> email() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(emailKey);
    } catch (error) {
      debugPrint('GazDirect: session email not read ($error)');
      return null;
    }
  }

  static Future<void> save({required String mode, String? email}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(modeKey, mode);
      if (email == null || email.isEmpty) {
        await prefs.remove(emailKey);
      } else {
        await prefs.setString(emailKey, email);
      }
    } catch (error) {
      debugPrint('GazDirect: session not saved ($error)');
    }
  }

  static Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(modeKey);
      await prefs.remove(emailKey);
    } catch (error) {
      debugPrint('GazDirect: session not cleared ($error)');
    }
  }
}

/// Where a launch should land.
enum LaunchRoute { onboarding, auth, home }

/// First launch → carousel. Someone who saw it but never chose a door → the
/// sign-up screen. Everyone else goes straight home.
Future<LaunchRoute> resolveLaunchRoute() async {
  if (!await OnboardingStore.hasSeen()) return LaunchRoute.onboarding;
  if (await SessionStore.mode() == null) return LaunchRoute.auth;
  return LaunchRoute.home;
}
