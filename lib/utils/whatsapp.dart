import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// How a screen opens a WhatsApp chat. Injectable so widget tests can record
/// the link without a platform plugin.
typedef WhatsAppLauncher = Future<bool> Function(Uri uri);

/// Hands [uri] to WhatsApp (or the browser when the app is not installed).
///
/// Returns false when the platform refused the launch, so the caller can show
/// the number instead of failing silently.
Future<bool> openWhatsApp(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (error) {
    debugPrint('GazDirect: WhatsApp launch failed ($error)');
    return false;
  }
}
