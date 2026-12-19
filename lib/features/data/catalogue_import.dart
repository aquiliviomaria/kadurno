import '../../core/errors/app_error.dart';
import '../../core/money/money.dart';
import '../foundation/foundation_service.dart';

ProductInput importProductRow(
  List<String> row,
  Map<String, String> mapping,
  List<CatalogItem> existing, {
  int defaultMargin = 500,
  Map<String, String> units = productUnits,
}) {
  String cell(String key, [String fallback = '']) {
    final column = int.tryParse(mapping[key] ?? '');
    return column == null ? fallback : row[column].trim();
  }

  final code = cell('codigo').toUpperCase(), barcode = cell('barras');
  final matches = existing
      .where(
        (p) =>
            (code.isNotEmpty && p.product.code == code) ||
            (barcode.isNotEmpty && p.product.barcode == barcode),
      )
      .toList();
  if (matches.length > 1) {
    throw const AppError('Código e barras identificam produtos diferentes.');
  }
  final old = matches.firstOrNull;
  final unit = cell('unidade', old?.product.unit ?? 'unit');
  if (!units.containsKey(unit)) {
    throw const AppError('Unidade desconhecida.');
  }
  final active = cell('activo', old?.product.active == false ? '0' : '1');
  if (!['0', '1'].contains(active)) {
    throw const AppError('Activo deve ser 1 ou 0.');
  }
  return ProductInput(
    id: old?.product.id,
    expectedRevision: old?.product.revision,
    name: cell('nome'),
    costMinor: Money.parse(cell('custo')).minor,
    priceMinor: Money.parse(cell('preco')).minor,
    category: cell('categoria', old?.category ?? ''),
    code: cell('codigo', old?.product.code ?? ''),
    barcode: cell('barras', old?.product.barcode ?? ''),
    description: old?.product.description ?? '',
    unit: unit,
    active: active == '1',
    minimum: quantity(
      cell('minimo', quantityText(amount(old?.metadata ?? {}, 'minimum'))),
    ),
    margin: Money.parse(
      cell(
        'margem',
        Money(old?.metadata['margin'] as int? ?? defaultMargin)
            .format('')
            .trim(),
      ),
    ).minor,
    photo: label(old?.metadata ?? {}, 'photo'),
    reason: 'Importação de catálogo',
  );
}
