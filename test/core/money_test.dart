import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/core/money/money.dart';
import 'package:kadurno/core/errors/app_error.dart';

void main() {
  test('decimal input is exact and never uses floating point', () {
    expect(Money.parse('0,10').minor + Money.parse('0.20').minor, 30);
    expect(Money.parse('337,50').format(), '337,50 MT');
    for (final invalid in [
      '1.234,56',
      '-10',
      'NaN',
      '1e3',
      '0.001',
      '',
      '90 000',
    ]) {
      expect(() => Money.parse(invalid), throwsA(isA<AppError>()));
    }
  });
  test('margin and markup represent different formulas', () {
    expect(Money.parse('100').withMargin(2000).minor, 12500);
    expect(Money.parse('100').withMarkup(2000).minor, 12000);
    expect(Money.parse('10').withMargin(500).minor, 1053);
    expect(Money.parse('10').withMarkup(500).minor, 1050);
    expect(() => Money(1).withMargin(10000), throwsA(isA<AppError>()));
    expect(() => Money(1).withMargin(-1), throwsA(isA<AppError>()));
  });
  test('commercial rounding handles ties and exact multiples', () {
    final value = Money.parse('26,67');
    expect(value.rounded(PriceRounding.nearest).minor, 2700);
    expect(value.rounded(PriceRounding.up).minor, 2700);
    expect(value.rounded(PriceRounding.down).minor, 2600);
    expect(value.rounded(PriceRounding.five).minor, 2500);
    expect(value.rounded(PriceRounding.ten).minor, 3000);
    expect(Money.parse('27,50').rounded(PriceRounding.five).minor, 3000);
    expect(Money.parse('25').rounded(PriceRounding.up).minor, 2500);
  });
  test('round directly to final unit to avoid double rounding', () {
    // 10000 / 2867 = 3.4879... cents: at integer price scale this is 34.879 MT.
    // 34.995 MT rounded first to cents would incorrectly become 35 then round up.
    expect(Money(3499).withMarkup(1, rounding: PriceRounding.up).minor, 3500);
    expect(Money(100).withMargin(9999).minor, 1000000);
  });
  test('overflow is rejected before converting BigInt to int', () {
    expect(
      () => Money(Money.maxMinor).withMargin(9999),
      throwsA(isA<AppError>()),
    );
    expect(() => Money(Money.maxMinor + 1), throwsA(isA<AppError>()));
    expect(Money(0).withMargin(500).minor, 0);
  });
}
