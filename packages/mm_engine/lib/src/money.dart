/// How to round when an integer division is not exact.
/// The game never rounds silently: every caller must pick a mode.
enum RoundingMode {
  /// Towards negative infinity (7/2 -> 3, -7/2 -> -4).
  floor,

  /// Towards positive infinity (7/2 -> 4, -7/2 -> -3).
  ceil,

  /// Halves go away from zero (5/2 -> 3, -5/2 -> -3).
  halfAwayFromZero,
}

/// Integer division with an explicit rounding mode. [denominator] must be > 0.
int divideRounded(int numerator, int denominator, RoundingMode mode) {
  if (denominator <= 0) {
    throw ArgumentError.value(denominator, 'denominator', 'must be > 0');
  }
  final int quotient = numerator ~/ denominator; // truncates towards zero
  final int remainder = numerator.remainder(denominator); // sign of numerator
  if (remainder == 0) return quotient;

  switch (mode) {
    case RoundingMode.floor:
      return remainder < 0 ? quotient - 1 : quotient;
    case RoundingMode.ceil:
      return remainder > 0 ? quotient + 1 : quotient;
    case RoundingMode.halfAwayFromZero:
      if (remainder.abs() * 2 >= denominator) {
        return numerator < 0 ? quotient - 1 : quotient + 1;
      }
      return quotient;
  }
}

/// An amount of fictional rupees stored as whole paise (1 rupee = 100 paise).
/// Integers only, so there are no floating-point errors.
class Money implements Comparable<Money> {
  const Money(this.minor);

  /// Creates money from whole rupees.
  factory Money.rupees(int rupees) => Money(rupees * 100);

  static const Money zero = Money(0);

  /// Amount in paise.
  final int minor;

  Money operator +(Money other) => Money(minor + other.minor);
  Money operator -(Money other) => Money(minor - other.minor);
  Money operator -() => Money(-minor);

  /// Multiplies by a whole quantity, e.g. price * shares.
  Money times(int quantity) => Money(minor * quantity);

  /// Takes [basisPoints] of this amount (100 bp = 1%, 10000 bp = 100%).
  Money percentBp(int basisPoints, RoundingMode mode) =>
      Money(divideRounded(minor * basisPoints, 10000, mode));

  bool operator <(Money other) => minor < other.minor;
  bool operator <=(Money other) => minor <= other.minor;
  bool operator >(Money other) => minor > other.minor;
  bool operator >=(Money other) => minor >= other.minor;

  bool get isZero => minor == 0;
  bool get isNegative => minor < 0;

  @override
  int compareTo(Money other) => minor.compareTo(other.minor);

  @override
  bool operator ==(Object other) => other is Money && other.minor == minor;

  @override
  int get hashCode => minor.hashCode;

  @override
  String toString() {
    final String sign = minor < 0 ? '-' : '';
    final int absolute = minor.abs();
    final String paise = (absolute % 100).toString().padLeft(2, '0');
    return '$sign₹${absolute ~/ 100}.$paise';
  }
}
