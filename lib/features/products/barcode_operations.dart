part of '../foundation/foundation_service.dart';

extension BarcodeOperations on FoundationService {
  Future<CatalogItem?> findBarcode(String code) async =>
      (await listProducts(includeInactive: true))
          .where((p) => p.matchesBarcode(code))
          .firstOrNull;

  Future<void> _validateBarcodes(String productId, Set<String> codes) async {
    if (codes.length > 5000 ||
        codes.any((c) => c.trim() != c || c.isEmpty || c.length > 128)) {
      throw const AppError(
        'Verifique os códigos de barras (até 128 caracteres por código).',
      );
    }
    if (codes.isEmpty) return;
    final rows = await _rows(
      '''SELECT p.id,p.barcode,m.data FROM products p
      LEFT JOIN business_records m ON m.id='meta:' || p.id
      WHERE p.business_id=? AND p.id<>?''',
      [business!.id, productId],
    );
    for (final row in rows) {
      final meta = row['data'] == null
          ? <String, dynamic>{}
          : jsonDecode(row['data'] as String) as Map;
      final used = <String>{
        if (row['barcode'] != null) row['barcode'] as String,
        ...((meta['barcodes'] as List?) ?? const []).cast<String>(),
      };
      if (used.intersection(codes).isNotEmpty) {
        throw const AppError(
          'Já existe um produto com este código de barras. Seleccione o produto existente.',
        );
      }
    }
  }

  Future<void> _attachBarcodes(
    Account actor,
    String productId,
    List<String> codes,
  ) async {
    final p = await _product(productId);
    if (codes.isEmpty) return;
    final rows = await _rows('SELECT * FROM business_records WHERE id=?', [
      'meta:$productId',
    ]);
    final meta = rows.isEmpty ? null : BusinessRecord.from(rows.single);
    final old = <String>{
      if (p.barcode != null) p.barcode!,
      ...((meta?.data['barcodes'] as List?) ?? const []).cast<String>(),
    };
    if (codes.every(old.contains)) return;
    await _require(Capability.products);
    final next = {...old, ...codes};
    await _validateBarcodes(productId, next);
    await _put(
      actor,
      'product_meta',
      {...?meta?.data, 'product': productId, 'barcodes': next.toList()},
      id: 'meta:$productId',
      revision: meta?.revision,
    );
  }
}
