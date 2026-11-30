import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// What a `tel:` tap actually achieved.
enum PhoneCallResult {
  /// The platform handed the number to a dialler.
  diallerOpened,

  /// The link was accepted, but the browser may have nothing behind it:
  /// Chromium reports success for `tel:` even with no handler installed, so a
  /// caller must show the number rather than assume the call started.
  noDialler,

  /// There was nothing to open the number with.
  unavailable,
}

/// How a screen starts a call. Injectable so widget tests can record the
/// number without a platform plugin.
typedef PhoneLauncher = Future<PhoneCallResult> Function(String phone);

/// Opens the phone dialler for [phone].
///
/// Never returns `diallerOpened` on the web, where success cannot be observed,
/// so callers can show the number instead of failing silently.
Future<PhoneCallResult> callPhone(String phone) async {
  final number = phone.trim();
  if (number.isEmpty) return PhoneCallResult.unavailable;
  try {
    final opened = await launchUrl(
      Uri(scheme: 'tel', path: number),
      mode: LaunchMode.externalApplication,
    );
    if (!opened) return PhoneCallResult.unavailable;
    return kIsWeb ? PhoneCallResult.noDialler : PhoneCallResult.diallerOpened;
  } catch (error) {
    debugPrint('GazDirect: call failed ($error)');
    return PhoneCallResult.unavailable;
  }
}
