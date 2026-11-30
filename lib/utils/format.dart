/// Formats an integer amount as `7,900 FCFA`.
String fcfa(int amount) => '${thousands(amount)} FCFA';

/// A business day as `30/11/2026`, the label a cash report is read under.
String cashDayLabel(DateTime day) =>
    '${day.day.toString().padLeft(2, '0')}/'
    '${day.month.toString().padLeft(2, '0')}/${day.year}';

/// Formats a correction's change with its sign, e.g. `+500 FCFA` or
/// `-200 FCFA`, so a trail reads as what each correction did to the receipt.
String signedFcfa(int amount) => amount > 0 ? '+${fcfa(amount)}' : fcfa(amount);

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
