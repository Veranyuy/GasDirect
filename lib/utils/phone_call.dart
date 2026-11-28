import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens the phone dialler for [phone].
///
/// Returns false when the number is empty or the device/browser has no handler,
/// so callers can show their own message instead of failing silently.
Future<bool> callPhone(String phone) async {
  final number = phone.trim();
  if (number.isEmpty) return false;
  try {
    return await launchUrl(
      Uri(scheme: 'tel', path: number),
      mode: LaunchMode.externalApplication,
    );
  } catch (error) {
    debugPrint('GazDirect: call failed ($error)');
    return false;
  }
}
