import 'package:mm_engine/mm_engine.dart';
import 'package:test/test.dart';

void main() {
  group('Money', () {
    test('formats rupees and paise', () {
      expect(Money.rupees(5).toString(), '₹5.00');
      expect(const Money(12345).toString(), '₹123.45');
      expect(const Money(7).toString(), '₹0.07');
      expect(const Money(-5).toString(), '-₹0.05');
    });

    test('adds, subtracts and multiplies exactly', () {
      expect(Money.rupees(100) + Money.rupees(50), Money.rupees(150));
      expect(Money.rupees(100) - Money.rupees(150), Money.rupees(-50));
      expect(Money.rupees(100).times(3), Money.rupees(300));
      expect(-Money.rupees(2), Money.rupees(-2));
    });

    test('has no floating point error (0.1 + 0.2 style sums)', () {
      final Money tenPaise = const Money(10);
      final Money twentyPaise = const Money(20);
      expect(tenPaise + twentyPaise, const Money(30));
    });

    test('compares values', () {
      expect(Money.rupees(1) < Money.rupees(2), isTrue);
      expect(Money.rupees(2) >= Money.rupees(2), isTrue);
      expect(Money.zero.isZero, isTrue);
      expect(Money.rupees(-1).isNegative, isTrue);
      expect(const Money(5), equals(const Money(5)));
    });
  });

  group('divideRounded', () {
    test('exact division ignores the mode', () {
      for (final RoundingMode mode in RoundingMode.values) {
        expect(divideRounded(10, 5, mode), 2);
        expect(divideRounded(-10, 5, mode), -2);
      }
    });

    test('floor goes towards negative infinity', () {
      expect(divideRounded(7, 2, RoundingMode.floor), 3);
      expect(divideRounded(-7, 2, RoundingMode.floor), -4);
    });

    test('ceil goes towards positive infinity', () {
      expect(divideRounded(7, 2, RoundingMode.ceil), 4);
      expect(divideRounded(-7, 2, RoundingMode.ceil), -3);
    });

    test('halfAwayFromZero rounds halves away from zero', () {
      expect(divideRounded(5, 2, RoundingMode.halfAwayFromZero), 3);
      expect(divideRounded(-5, 2, RoundingMode.halfAwayFromZero), -3);
      expect(divideRounded(4, 3, RoundingMode.halfAwayFromZero), 1);
      expect(divideRounded(5, 3, RoundingMode.halfAwayFromZero), 2);
    });

    test('rejects a non-positive denominator', () {
      expect(
        () => divideRounded(1, 0, RoundingMode.floor),
        throwsArgumentError,
      );
    });
  });

  group('percentBp', () {
    test('takes a percentage with an explicit rounding mode', () {
      // 10% of 10.05 rupees = 1.005 rupees = 100.5 paise
      const Money amount = Money(1005);
      expect(amount.percentBp(1000, RoundingMode.floor), const Money(100));
      expect(amount.percentBp(1000, RoundingMode.ceil), const Money(101));
      expect(
        amount.percentBp(1000, RoundingMode.halfAwayFromZero),
        const Money(101),
      );
    });

    test('handles negative amounts', () {
      const Money amount = Money(-1005);
      expect(amount.percentBp(1000, RoundingMode.floor), const Money(-101));
      expect(amount.percentBp(1000, RoundingMode.ceil), const Money(-100));
    });

    test('20% of a price is exact when divisible', () {
      expect(
        Money.rupees(100).percentBp(2000, RoundingMode.floor),
        Money.rupees(20),
      );
    });
  });
}
