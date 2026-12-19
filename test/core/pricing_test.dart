import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/core/errors/app_error.dart';
import 'package:kadurno/core/money/money.dart';
import 'package:kadurno/core/money/pricing.dart';

void main() {
  test('fixed profit accounts for fees and never rounds below the target', () {
    final plain = calculatePricing(
      totalCost: 45000,
      marginBps: 0,
      targetProfitMinor: 35000,
    );
    expect(plain.recommended, 80000);
    expect(plain.profit, 35000);
    for (final rounding in PriceRounding.values) {
      final taxed = calculatePricing(
        totalCost: 45000,
        marginBps: 0,
        targetProfitMinor: 35000,
        feesBps: 1250,
        rounding: rounding,
      );
      expect(taxed.profit, greaterThanOrEqualTo(35000));
    }
    final food = calculatePricing(
      totalCost: 20000,
      yieldMilli: 20000,
      marginBps: 0,
      targetProfitMinor: 10000,
    );
    expect(food.price, 1500);
    expect(food.profit * 20, 10000);
    expect(
      () => calculatePricing(
        totalCost: 45000,
        marginBps: 0,
        targetProfitMinor: 35000,
        feesBps: 10000,
      ),
      throwsA(isA<AppError>()),
    );
  });

  test('service price includes variable fees and margin on revenue', () {
    // 2 h × 100 MT + 50 MT materials + 50 MT fixed costs.
    final r = calculatePricing(
      totalCost: 30000,
      marginBps: 3000,
      feesBps: 1000,
    );
    expect(r.recommended, 50000);
    expect(r.fees, 5000);
    expect(r.profit, 15000);
    expect(r.margin, 30);
    expect(r.markup, closeTo(1.666666, .00001));
    expect(r.costPerHundred + r.feesPerHundred + r.margin, 100);
  });
  test(
    'recipe yield and a manual price recalculate profit and effective margin',
    () {
      final r = calculatePricing(
        totalCost: 40000,
        yieldMilli: 20000,
        marginBps: 2000,
        feesBps: 500,
        manualPrice: 2500,
      );
      expect(r.cost, 2000);
      expect(r.recommended, 2667);
      expect(r.fees, 125);
      expect(r.profit, 375);
      expect(r.margin, 15);
      final loss = calculatePricing(
        totalCost: 40000,
        yieldMilli: 20000,
        marginBps: 2000,
        feesBps: 500,
        manualPrice: 1800,
      );
      expect(loss.profit, -290);
    },
  );
  test('invalid denominator, yield, zero price and overflow are rejected', () {
    for (final fees in [7000, 8000]) {
      expect(
        () =>
            calculatePricing(totalCost: 10000, marginBps: 3000, feesBps: fees),
        throwsA(isA<AppError>()),
      );
    }
    expect(
      () => calculatePricing(totalCost: 10000, marginBps: 0, yieldMilli: 0),
      throwsA(isA<AppError>()),
    );
    expect(
      () => calculatePricing(totalCost: 10000, marginBps: 0, manualPrice: 0),
      throwsA(isA<AppError>()),
    );
    expect(
      () => calculatePricing(totalCost: Money.maxMinor, marginBps: 9999),
      throwsA(isA<AppError>()),
    );
  });
  test('commercial rounding is applied to the exact price once', () {
    final r = calculatePricing(
      totalCost: 10001,
      yieldMilli: 3000,
      marginBps: 2000,
      feesBps: 500,
      rounding: PriceRounding.up,
    );
    expect(r.recommended, 4500);
  });
}
