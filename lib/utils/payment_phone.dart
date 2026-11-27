import '../models/payment_method.dart';

/// Cameroon mobile money numbers, per network.
///
/// MTN: 67, 650–654, 680–684 · Orange: 69, 655–659, 685–689.
class PaymentPhone {
  const PaymentPhone._();

  /// Strips spaces, punctuation and a +237 / 00237 country prefix.
  static String normalize(String raw) {
    var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('00237')) {
      digits = digits.substring(5);
    } else if (digits.startsWith('237') && digits.length > 9) {
      digits = digits.substring(3);
    }
    return digits;
  }

  /// Any Cameroonian mobile number, used for the cash contact field.
  static bool isCameroonNumber(String raw) {
    final digits = normalize(raw);
    return digits.length == 9 && digits.startsWith('6');
  }

  static bool isValid(String raw, PaymentMethod method) {
    if (!method.isMobileMoney) return true;
    final digits = normalize(raw);
    if (digits.length != 9 || !digits.startsWith('6')) return false;

    final prefix = int.parse(digits.substring(0, 3));
    if (method == PaymentMethod.mtnMomo) {
      return digits.startsWith('67') ||
          _within(prefix, 650, 654) ||
          _within(prefix, 680, 684);
    }
    return digits.startsWith('69') ||
        _within(prefix, 655, 659) ||
        _within(prefix, 685, 689);
  }

  static bool _within(int value, int min, int max) =>
      value >= min && value <= max;

  /// `671234567` → `6 71 23 45 67`; anything else is returned untouched.
  static String pretty(String raw) {
    final digits = normalize(raw);
    if (digits.length != 9) return raw;
    return '${digits[0]} ${digits.substring(1, 3)} ${digits.substring(3, 5)} '
        '${digits.substring(5, 7)} ${digits.substring(7)}';
  }
}
