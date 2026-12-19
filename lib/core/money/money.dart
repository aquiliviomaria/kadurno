import '../errors/app_error.dart';

enum PriceRounding { cent, nearest, up, down, five, ten }

/// Money uses integer hundredths. BigInt intermediates prevent silent overflow.
class Money {
  Money(this.minor) {
    if (minor < 0 || minor > maxMinor) {
      throw const AppError('Valor monetário fora do limite.');
    }
  }
  static const maxMinor = 9000000000000;
  final int minor;

  factory Money.parse(String input) {
    final clean = input.trim().replaceAll(',', '.');
    if (!RegExp(r'^\d{1,11}(\.\d{1,2})?$').hasMatch(clean)) {
      throw const AppError(
        'Introduza um valor positivo com até duas casas decimais, sem separadores de milhares.',
      );
    }
    final parts = clean.split('.');
    final units = BigInt.parse(parts[0]);
    final cents = parts.length == 1
        ? BigInt.zero
        : BigInt.parse(parts[1].padRight(2, '0'));
    return Money(_checked(units * BigInt.from(100) + cents));
  }

  String format([String currency = 'MZN']) =>
      '${minor ~/ 100},${(minor % 100).toString().padLeft(2, '0')} ${currency == 'MZN' ? 'MT' : currency}';

  Money withMargin(
    int basisPoints, {
    PriceRounding rounding = PriceRounding.cent,
  }) {
    if (basisPoints < 0 || basisPoints >= 10000) {
      throw const AppError('A margem deve ser entre 0% e menos de 100%.');
    }
    return _roundRatio(
      BigInt.from(minor) * BigInt.from(10000),
      BigInt.from(10000 - basisPoints),
      rounding,
    );
  }

  Money withMarkup(
    int basisPoints, {
    PriceRounding rounding = PriceRounding.cent,
  }) {
    if (basisPoints < 0 || basisPoints > 1000000) {
      throw const AppError('O acréscimo deve ser entre 0% e 10.000%.');
    }
    return _roundRatio(
      BigInt.from(minor) * BigInt.from(10000 + basisPoints),
      BigInt.from(10000),
      rounding,
    );
  }

  Money rounded(PriceRounding rounding) =>
      _roundRatio(BigInt.from(minor), BigInt.one, rounding);

  /// Rounds the exact rational once, directly to the final commercial step.
  static Money _roundRatio(
    BigInt numerator,
    BigInt denominator,
    PriceRounding rounding,
  ) {
    final step = switch (rounding) {
      PriceRounding.cent => 1,
      PriceRounding.five => 500,
      PriceRounding.ten => 1000,
      _ => 100,
    };
    final divisor = denominator * BigInt.from(step);
    var quotient = numerator ~/ divisor;
    final remainder = numerator % divisor;
    if (rounding == PriceRounding.up && remainder > BigInt.zero) {
      quotient += BigInt.one;
    } else if (rounding != PriceRounding.down &&
        rounding != PriceRounding.up &&
        remainder * BigInt.two >= divisor) {
      quotient += BigInt.one;
    }
    return Money(_checked(quotient * BigInt.from(step)));
  }

  static int _checked(BigInt value) {
    if (value < BigInt.zero || value > BigInt.from(maxMinor)) {
      throw const AppError('O resultado excede o limite monetário.');
    }
    return value.toInt();
  }
}

class PriceQuote {
  const PriceQuote(this.total, this.unitCost, this.minimum, this.recommended);
  final Money total, unitCost, minimum, recommended;
}

PriceQuote priceQuote({
  required int totalMinor,
  required int quantityMilli,
  required int basisPoints,
  bool markup = false,
  PriceRounding rounding = PriceRounding.cent,
}) {
  final total = Money(totalMinor);
  if (quantityMilli <= 0) {
    throw const AppError('A quantidade comprada deve ser maior que zero.');
  }
  if (basisPoints < 0 ||
      (!markup && basisPoints >= 10000) ||
      (markup && basisPoints > 1000000)) {
    throw const AppError('Percentagem inválida para este cálculo.');
  }
  final numerator = BigInt.from(totalMinor) * BigInt.from(1000),
      denominator = BigInt.from(quantityMilli);
  final unitCost = Money._roundRatio(
    numerator,
    denominator,
    PriceRounding.cent,
  );
  final minimum = Money(
    ((numerator + denominator - BigInt.one) ~/ denominator).toInt(),
  );
  final recommended = Money._roundRatio(
    numerator * BigInt.from(markup ? 10000 + basisPoints : 10000),
    denominator * BigInt.from(markup ? 10000 : 10000 - basisPoints),
    rounding,
  );
  return PriceQuote(total, unitCost, minimum, recommended);
}
