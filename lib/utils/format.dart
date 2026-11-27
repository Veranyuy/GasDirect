/// Formats an integer amount as `7,900 FCFA`.
String fcfa(int amount) => '${thousands(amount)} FCFA';

/// Formats an integer with thousands separators, e.g. `8,700`.
String thousands(int value) {
  final digits = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return value < 0 ? '-$buffer' : buffer.toString();
}
