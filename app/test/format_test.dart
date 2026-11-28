import 'package:flutter_test/flutter_test.dart';
import 'package:mm_engine/mm_engine.dart';
import 'package:market_mayhem/core/format.dart';

void main() {
  test('groupIndian groups the Indian way', () {
    expect(groupIndian(0), '0');
    expect(groupIndian(999), '999');
    expect(groupIndian(1000), '1,000');
    expect(groupIndian(100000), '1,00,000');
    expect(groupIndian(1234567), '12,34,567');
  });

  test('rupees shows paise only when needed', () {
    expect(rupees(Money.rupees(100000)), '₹1,00,000');
    expect(rupees(const Money(12345)), '₹123.45');
    expect(rupees(const Money(-25000)), '-₹250');
  });

  test('rupees plus sign only for positive amounts', () {
    expect(rupees(Money.rupees(20), plus: true), '+₹20');
    expect(rupees(Money.zero, plus: true), '₹0');
    expect(rupees(Money.rupees(-20), plus: true), '-₹20');
  });

  test('parseRupees accepts valid input', () {
    expect(parseRupees('1500'), Money.rupees(1500));
    expect(parseRupees('1,500'), Money.rupees(1500));
    expect(parseRupees('₹99.5'), const Money(9950));
    expect(parseRupees(' 7.25 '), const Money(725));
  });

  test('parseRupees rejects invalid input', () {
    expect(parseRupees(''), isNull);
    expect(parseRupees('abc'), isNull);
    expect(parseRupees('-5'), isNull);
    expect(parseRupees('1.234'), isNull);
  });
}
