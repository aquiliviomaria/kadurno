part of '../foundation/foundation_service.dart';

class StockIntakeLine {
  const StockIntakeLine({
    this.productId,
    this.newProduct,
    required this.quantity,
    required this.unit,
    required this.goods,
    this.extra = 0,
    this.barcodes = const [],
    this.salePrice,
    this.expectedRevision,
  });
  final String? productId;
  final ProductInput? newProduct;
  final int quantity, goods, extra;
  final String unit;
  final List<String> barcodes;
  final int? salePrice, expectedRevision;
  Json get fingerprint => {
    'product': productId,
    'quantity': quantity,
    'unit': unit,
    'goods': goods,
    'extra': extra,
    'barcodes': [...barcodes]..sort(),
    'salePrice': salePrice,
    'revision': expectedRevision,
    if (newProduct case final p?)
      'new': {
        'name': p.name,
        'category': p.category,
        'barcode': p.barcode,
        'barcodes': p.barcodes,
        'unit': p.unit,
        'cost': p.costMinor,
        'price': p.priceMinor,
        'photo': p.photo,
        'margin': p.margin,
      },
  };
}

extension StockIntakeOperations on FoundationService {
  Future<String> confirmStockIntake({
    required String requestId,
    required String establishment,
    required List<StockIntakeLine> lines,
    String method = 'cash',
  }) => _operation(Capability.inventory, (actor, store) async {
    if (!business!.commercial || establishment != store) {
      throw const AppError(
        'A Loja seleccionada mudou. Regresse à loja onde iniciou este registo.',
      );
    }
    if (!RegExp(r'^[a-zA-Z0-9-]{1,80}$').hasMatch(requestId) ||
        lines.isEmpty ||
        lines.length > 200) {
      throw const AppError('Adicione entre 1 e 200 produtos diferentes.');
    }
    if (lines.fold<int>(0, (n, l) => n + (l.newProduct?.photo?.length ?? 0)) >
        20000000) {
      throw const AppError(
        'Há demasiadas fotografias nesta entrada. Divida os produtos em duas entradas.',
      );
    }
    final hash = await Sha256().hash(
      utf8.encode(
        jsonEncode({
          'store': store,
          'method': method,
          'lines': lines.map((l) => l.fingerprint).toList(),
        }),
      ),
    );
    final fingerprint = hash.bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    final id = 'intake:$requestId';
    final existing = await _rows('SELECT * FROM business_records WHERE id=?', [
      id,
    ]);
    if (existing.isNotEmpty) {
      final record = BusinessRecord.from(existing.single);
      if (existing.single['business_id'] != business!.id ||
          record.storeId != store ||
          record.kind != 'stock_intake' ||
          record.text('fingerprint') != fingerprint) {
        throw const AppError(
          'Este registo já foi confirmado com outros dados. Inicie um novo registo.',
        );
      }
      return id;
    }
    final purchases = <String>[], products = <String>{};
    var total = 0;
    for (final line in lines) {
      if ((line.productId == null) == (line.newProduct == null)) {
        throw const AppError(
          'Seleccione um produto existente ou preencha o novo produto.',
        );
      }
      Money(line.goods);
      Money(line.extra);
      final acquisition = line.goods + line.extra;
      Money(acquisition);
      String productId;
      if (line.newProduct case final p?) {
        if (p.id != null || p.initialQuantity != 0 || !p.active) {
          throw const AppError('Novo produto inválido.');
        }
        final converted = convertMeasure(
          line.quantity,
          await _unit(line.unit),
          await _unit(p.unit),
        );
        if (converted <= 0 ||
            p.costMinor != proportional(acquisition, 1000, converted)) {
          throw const AppError(
            'Verifique o custo e a quantidade do novo produto.',
          );
        }
        productId = await _saveProduct(p, refreshAfter: false);
      } else {
        productId = line.productId!;
      }
      if (!products.add(productId)) {
        throw const AppError(
          'Agrupe as quantidades do mesmo produto numa linha.',
        );
      }
      var p = await _product(productId);
      if (!p.active) {
        throw const AppError(
          'Este produto está desactivado. Active-o em Produtos.',
        );
      }
      await _attachBarcodes(actor, productId, line.barcodes);
      final qty = convertMeasure(
        line.quantity,
        await _unit(line.unit),
        await _unit(p.unit),
      );
      if (line.salePrice != null && line.salePrice != p.priceMinor) {
        final categories = await _rows(
          'SELECT name FROM product_categories WHERE id=?',
          [p.categoryId ?? ''],
        );
        await _saveProduct(
          ProductInput(
            id: p.id,
            expectedRevision: line.expectedRevision,
            name: p.name,
            category: categories.isEmpty
                ? ''
                : label(categories.single, 'name'),
            code: p.code ?? '',
            barcode: p.barcode ?? '',
            description: p.description,
            unit: p.unit,
            costMinor: p.costMinor,
            priceMinor: line.salePrice!,
            reason: 'Preço confirmado no registo em massa',
          ),
          refreshAfter: false,
        );
        p = await _product(productId);
      }
      purchases.add(
        await _purchase(
          actor,
          store,
          productId: productId,
          quantity: qty,
          total: line.goods,
          transport: line.extra,
          paid: acquisition,
          method: method,
          batch: id,
        ),
      );
      total += acquisition;
      Money(total);
    }
    return _put(
      actor,
      'stock_intake',
      {
        'purchases': purchases,
        'total': total,
        'fingerprint': fingerprint,
        'user': actor.name,
      },
      store: store,
      id: id,
    );
  });
}
