part of '../foundation/foundation_service.dart';

class MeasureUnit {
  const MeasureUnit(
    this.id,
    this.name,
    this.symbol,
    this.category,
    this.factor, {
    this.fractional = true,
    this.base = '',
  });
  final String id, name, symbol, category, base;
  final int factor;
  final bool fractional;
  factory MeasureUnit.from(BusinessRecord r) => MeasureUnit(
    r.id,
    r.text('name'),
    r.text('symbol'),
    r.text('category'),
    r.number('factor'),
    fractional: r.data['fractional'] == true,
    base: r.text('base'),
  );
}

const standardUnits = [
  MeasureUnit('unit', 'Unidade', 'un', 'count', 1000000, fractional: false),
  MeasureUnit('kg', 'Quilograma', 'kg', 'mass', 1000000000),
  MeasureUnit('g', 'Grama', 'g', 'mass', 1000000),
  MeasureUnit('l', 'Litro', 'L', 'volume', 1000000000),
  MeasureUnit('ml', 'Mililitro', 'ml', 'volume', 1000000),
  MeasureUnit('box', 'Caixa', 'cx', 'box', 1000000, fractional: false),
  MeasureUnit('bag', 'Saco', 'sc', 'bag', 1000000, fractional: false),
  MeasureUnit('pack', 'Pacote', 'pct', 'pack', 1000000, fractional: false),
  MeasureUnit('dozen', 'Dúzia', 'dz', 'count', 12000000, fractional: false),
];
int convertMeasure(int value, MeasureUnit from, MeasureUnit to) {
  if (value < 0 ||
      from.category != to.category ||
      from.factor <= 0 ||
      to.factor <= 0) {
    throw const AppError('Escolha unidades compatíveis.');
  }
  final numerator = BigInt.from(value) * BigInt.from(from.factor),
      divisor = BigInt.from(to.factor);
  if (numerator % divisor != BigInt.zero) {
    throw const AppError(
      'Esta conversão precisa de mais de três casas decimais.',
    );
  }
  final result = numerator ~/ divisor;
  if (result > BigInt.from(Money.maxMinor) ||
      (!to.fractional && result % BigInt.from(1000) != BigInt.zero)) {
    throw const AppError('Quantidade incompatível com a unidade escolhida.');
  }
  return result.toInt();
}

extension UnitOperations on FoundationService {
  Map<String, String> get unitLabels => {for (final u in units) u.id: u.name};
  MeasureUnit unitDefinition(String id) => units.firstWhere(
    (u) => u.id == id,
    orElse: () => throw const AppError('Unidade desconhecida.'),
  );
  Future<List<MeasureUnit>> _loadUnits() async => [
    ...standardUnits,
    ...(await _rows(
      "SELECT * FROM business_records WHERE business_id=? AND kind='unit'",
      [business!.id],
    )).map((r) => MeasureUnit.from(BusinessRecord.from(r))),
  ];
  Future<MeasureUnit> _unit(String id) async => (await _loadUnits()).firstWhere(
    (u) => u.id == id,
    orElse: () => throw const AppError('Unidade inválida.'),
  );
  Future<String> saveUnit({
    required String name,
    required String symbol,
    String base = '',
    String factor = '1',
    String category = '',
    bool fractional = true,
  }) => _operation(null, (actor, store) async {
    FoundationService.requiredText(name, 'Nome');
    FoundationService.requiredText(symbol, 'Símbolo');
    if (name.length > 80 || symbol.length > 16) {
      throw const AppError('Nome ou símbolo demasiado longo.');
    }
    final existing = await _loadUnits();
    if (existing.any(
      (u) =>
          u.name.toLowerCase() == name.trim().toLowerCase() ||
          u.symbol.toLowerCase() == symbol.trim().toLowerCase(),
    )) {
      throw const AppError('Já existe uma unidade com esse nome ou símbolo.');
    }
    final id = 'unit:${_uuid.v4()}';
    var unitCategory = 'custom:$id';
    var canonicalFactor = 1000000;
    if (base.isNotEmpty) {
      final parent = await _unit(base);
      unitCategory = parent.category;
      final clean = factor.trim().replaceAll(',', '.');
      if (!RegExp(r'^\d{1,6}(\.\d{1,6})?$').hasMatch(clean)) {
        throw const AppError(
          'Use um factor positivo com até seis casas decimais.',
        );
      }
      final pieces = clean.split('.');
      final scaled =
          int.parse(pieces.first) * 1000000 +
          (pieces.length == 1 ? 0 : int.parse(pieces.last.padRight(6, '0')));
      final product = BigInt.from(parent.factor) * BigInt.from(scaled);
      if (scaled <= 0 ||
          product % BigInt.from(1000000) != BigInt.zero ||
          product ~/ BigInt.from(1000000) > BigInt.from(Money.maxMinor)) {
        throw const AppError('Factor fora da precisão suportada.');
      }
      canonicalFactor = (product ~/ BigInt.from(1000000)).toInt();
    }
    return _put(actor, 'unit', {
      'name': name.trim(),
      'symbol': symbol.trim(),
      'base': base,
      'category': unitCategory,
      'group': category.trim(),
      'factor': canonicalFactor,
      'fractional': fractional,
    }, id: id);
  });
}
