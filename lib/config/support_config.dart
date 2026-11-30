/// Customer support contact points.
///
/// The launch values live here so a number change is one edit, and both can be
/// overridden at build time without touching code:
///
///   flutter build web \
///     --dart-define=SUPPORT_PHONE="+237 6 90 00 00 00" \
///     --dart-define=SUPPORT_WHATSAPP=237690000000
///
/// `SUPPORT_WHATSAPP` is the number in international form without `+` or
/// spaces (`2376XXXXXXXX`). A plain nine-digit Cameroon number is accepted too
/// and gets the `237` country code added for the wa.me link.
class SupportConfig {
  const SupportConfig._();

  /// Number the call button dials, displayed exactly as written.
  static const String phoneNumber = String.fromEnvironment(
    'SUPPORT_PHONE',
    defaultValue: '+237 6 90 00 00 00',
  );

  /// Number behind the WhatsApp button.
  static const String whatsappNumber = String.fromEnvironment(
    'SUPPORT_WHATSAPP',
    defaultValue: '237690000000',
  );

  /// Where written support requests are copied for the team.
  static const String email = String.fromEnvironment(
    'SUPPORT_EMAIL',
    defaultValue: 'support@gazdirect.cm',
  );

  /// Digits only, with the Cameroon country code, for `https://wa.me/...`.
  static String get whatsappDigits {
    final digits = whatsappNumber.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.length == 9 ? '237$digits' : digits;
  }

  /// A one-tap chat link carrying the customer's first message.
  static Uri whatsappUri({required String message}) => Uri.parse(
    'https://wa.me/$whatsappDigits?text=${Uri.encodeQueryComponent(message)}',
  );
}
