import '../errors/app_error.dart';
import 'money.dart';

class PricingResult {
  const PricingResult({
    required this.cost,
    required this.recommended,
    required this.price,
    required this.fees,
    required this.profit,
  });
  final int cost, recommended, price, fees, profit;
  double get margin => profit * 100 / price;
  double get markup => cost == 0 ? 0 : price / cost;
  double get costPerHundred => cost * 100 / price;
  double get feesPerHundred => fees * 100 / price;
}

PricingResult calculatePricing({
  required int totalCost,
  int yieldMilli = 1000,
  required int marginBps,
  int feesBps = 0,
  int? targetProfitMinor,
  int? manualPrice,
  PriceRounding rounding = PriceRounding.cent,
}) {
  if (feesBps < 0 ||
      marginBps < 0 ||
      feesBps + (targetProfitMinor == null ? marginBps : 0) >= 10000) {
    throw const AppError(
      'As taxas e a margem, juntas, devem ser inferiores a 100%.',
    );
  }
  if (totalCost <= 0) {
    throw const AppError('Introduza um custo maior que zero.');
  }
  final quote = priceQuote(
    totalMinor: totalCost,
    quantityMilli: yieldMilli,
    basisPoints: feesBps + (targetProfitMinor == null ? marginBps : 0),
    rounding: rounding,
  );
  var recommended = quote.recommended.minor;
  if (targetProfitMinor != null) {
    Money(targetProfitMinor);
    final numerator =
        (BigInt.from(totalCost) + BigInt.from(targetProfitMinor)) *
        BigInt.from(1000) *
        BigInt.from(10000);
    final denominator = BigInt.from(yieldMilli) * BigInt.from(10000 - feesBps);
    final minimum = Money(
      ((numerator + denominator - BigInt.one) ~/ denominator).toInt(),
    );
    final rounded = minimum.rounded(rounding).minor;
    // A requested profit must still be met after commercial rounding.
    final step = switch (rounding) {
      PriceRounding.cent => 1,
      PriceRounding.five => 500,
      PriceRounding.ten => 1000,
      _ => 100,
    };
    recommended = rounded < minimum.minor ? rounded + step : rounded;
    Money(recommended);
  }
  final price = manualPrice ?? recommended;
  Money(price);
  if (price <= 0) {
    throw const AppError('O preço final deve ser maior que zero.');
  }
  final fee =
      ((BigInt.from(price) * BigInt.from(feesBps) + BigInt.from(5000)) ~/
              BigInt.from(10000))
          .toInt();
  return PricingResult(
    cost: quote.unitCost.minor,
    recommended: recommended,
    price: price,
    fees: fee,
    profit: price - quote.unitCost.minor - fee,
  );
}
