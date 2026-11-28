import 'package:mm_engine/mm_engine.dart';

/// Groups digits the Indian way: 1234567 -> "12,34,567".
/// [n] must not be negative.
String groupIndian(int n) {
  final String digits = n.toString();
  if (digits.length <= 3) return digits;

  final String lastThree = digits.substring(digits.length - 3);
  String rest = digits.substring(0, digits.length - 3);
  final List<String> parts = <String>[];
  while (rest.length > 2) {
    parts.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) parts.insert(0, rest);
  return '${parts.join(',')},$lastThree';
}

/// Formats money for display: "₹1,00,000", "-₹250", "₹123.45".
/// Paise are shown only when they are not zero. With [plus], positive
/// amounts get a leading "+", which suits price changes.
String rupees(Money amount, {bool plus = false}) {
  final int absolute = amount.minor.abs();
  final int whole = absolute ~/ 100;
  final int paise = absolute % 100;

  final String sign =
      amount.minor < 0 ? '-' : (plus && amount.minor > 0 ? '+' : '');
  final String tail = paise == 0 ? '' : '.${paise.toString().padLeft(2, '0')}';
  return '$sign₹${groupIndian(whole)}$tail';
}

/// Reads an amount typed by a player, such as "1500", "1,500" or "99.5".
/// Returns null if it is not a valid amount with at most two decimals.
Money? parseRupees(String text) {
  final String cleaned = text.trim().replaceAll(',', '').replaceAll('₹', '');
  final RegExp pattern = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$');
  final RegExpMatch? match = pattern.firstMatch(cleaned);
  if (match == null) return null;

  final int whole = int.parse(match.group(1)!);
  final String fraction = (match.group(2) ?? '').padRight(2, '0');
  final int paise = fraction.isEmpty ? 0 : int.parse(fraction);
  return Money(whole * 100 + paise);
}
