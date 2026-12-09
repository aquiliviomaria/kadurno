part of '../foundation/foundation_service.dart';

const productUnits = <String, String>{
  'unit': 'Unidade',
  'kg': 'Quilograma',
  'g': 'Grama',
  'l': 'Litro',
  'ml': 'Mililitro',
  'box': 'Caixa',
  'bag': 'Saco',
  'pack': 'Pacote',
  'dozen': 'Dúzia',
};

class ProductInput {
  const ProductInput({
    required this.name,
    required this.costMinor,
    required this.priceMinor,
    this.id,
    this.expectedRevision,
    this.category = '',
    this.code = '',
    this.barcode = '',
    this.description = '',
    this.unit = 'unit',
    this.active = true,
    this.reason = '',
    this.photo,
    this.minimum,
    this.margin,
  });
  final String? id;
  final int? expectedRevision;
  final String name, category, code, barcode, description, unit, reason;
  final int costMinor, priceMinor;
  final bool active;
  final String? photo;
  final int? minimum, margin;
}

class CatalogItem {
  const CatalogItem(this.product, this.category, [this.metadata = const {}]);
  final Product product;
  final String category;
  final Json metadata;
}

extension ProductOperations on FoundationService {
  Future<Account> _requireCommercial(Capability? permission) async {
    final actor = await _require(permission);
    final business = await (_db.select(
      _db.businesses,
    )..where((b) => b.id.equals(actor.businessId))).getSingle();
    if (!business.commercial && !business.poultry) {
      throw const AppError('O módulo comercial está desactivado.');
    }
    return actor;
  }

  Future<List<CatalogItem>> listProducts({
    String search = '',
    bool includeInactive = false,
  }) => _serial(() async {
    final generation = _sessionGeneration;
    final actor = await _requireCommercial(null);
    final rows =
        await (_db.select(_db.products)
              ..where(
                (p) =>
                    p.businessId.equals(actor.businessId) &
                    (includeInactive
                        ? const Constant(true)
                        : p.active.equals(true)),
              )
              ..orderBy([(p) => OrderingTerm.asc(p.name)]))
            .get();
    final categories = await (_db.select(
      _db.productCategories,
    )..where((c) => c.businessId.equals(actor.businessId))).get();
    if (generation != _sessionGeneration) {
      throw const AppError('A sessão foi bloqueada.');
    }
    final names = {for (final c in categories) c.id: c.name};
    final metadata = await _rows(
      "SELECT data FROM business_records WHERE kind='product_meta' AND business_id=?",
      [actor.businessId],
    );
    final extras = {
      for (final row in metadata)
        (jsonDecode(row['data'] as String) as Map)['product']:
            Map<String, dynamic>.from(jsonDecode(row['data'] as String) as Map),
    };
    final query = search.trim().toLowerCase();
    return rows
        .map(
          (p) => CatalogItem(p, names[p.categoryId] ?? '', extras[p.id] ?? {}),
        )
        .where(
          (item) =>
              '${item.product.name} ${item.product.code ?? ''} ${item.product.barcode ?? ''} ${item.category}'
                  .toLowerCase()
                  .contains(query),
        )
        .toList();
  });

  Future<List<ProductPriceChange>> productHistory(String productId) =>
      _serial(() async {
        final generation = _sessionGeneration;
        final actor = await _requireCommercial(Capability.products);
        final product =
            await (_db.select(_db.products)..where(
                  (p) =>
                      p.id.equals(productId) &
                      p.businessId.equals(actor.businessId),
                ))
                .getSingleOrNull();
        if (product == null) throw const AppError('Produto não encontrado.');
        final rows =
            await (_db.select(_db.productPriceChanges)
                  ..where((h) => h.productId.equals(productId))
                  ..orderBy([(h) => OrderingTerm.desc(h.revision)]))
                .get();
        if (generation != _sessionGeneration) {
          throw const AppError('A sessão foi bloqueada.');
        }
        return rows;
      });

  Future<String> saveProduct(ProductInput input) =>
      _serial(() => _saveProduct(input));

  Future<List<String>> importProducts(List<ProductInput> inputs) => _serial(
    () async {
      if (inputs.isEmpty || inputs.length > 10000) {
        throw const AppError('Importe entre 1 e 10.000 produtos por ficheiro.');
      }
      final generation = _sessionGeneration;
      final result = await _db.transaction(() async {
        await _requireCommercial(Capability.products);
        final ids = <String>[];
        for (final input in inputs) {
          ids.add(await _saveProduct(input, refreshAfter: false));
        }
        if (generation != _sessionGeneration) {
          throw const AppError('A sessão terminou. Importação cancelada.');
        }
        return ids;
      });
      await refresh();
      return result;
    },
  );

  Future<String> _saveProduct(
    ProductInput input, {
    bool refreshAfter = true,
  }) async {
    final name = FoundationService.requiredText(input.name, 'Produto');
    Money(input.costMinor);
    Money(input.priceMinor);
    if (!productUnits.containsKey(input.unit)) {
      throw const AppError('Unidade de medida inválida.');
    }
    final category = input.category.trim(),
        code = input.code.trim().toUpperCase(),
        barcode = input.barcode.trim();
    if (category.length > 80 ||
        code.length > 64 ||
        barcode.length > 128 ||
        input.description.length > 500 ||
        input.reason.length > 200) {
      throw const AppError('Um dos campos excede o tamanho permitido.');
    }
    final productId = input.id ?? _uuid.v4();
    await _db.transaction(() async {
      final actor = await _requireCommercial(Capability.products);
      final old =
          await (_db.select(_db.products)..where(
                (p) =>
                    p.id.equals(productId) &
                    p.businessId.equals(actor.businessId),
              ))
              .getSingleOrNull();
      if (input.id != null && old == null) {
        throw const AppError('Produto não encontrado.');
      }
      if (old != null && old.revision != input.expectedRevision) {
        throw const AppError(
          'Este produto foi alterado. Feche e volte a abrir para editar a versão actual.',
        );
      }
      final priceChanged =
          old == null ||
          old.costMinor != input.costMinor ||
          old.priceMinor != input.priceMinor;
      if (old != null && priceChanged && input.reason.trim().isEmpty) {
        throw const AppError(
          'Indique o motivo da alteração do custo ou preço.',
        );
      }
      final sameCode = code.isEmpty
          ? null
          : await (_db.select(_db.products)..where(
                  (p) =>
                      p.businessId.equals(actor.businessId) &
                      p.code.equals(code),
                ))
                .getSingleOrNull();
      final sameBarcode = barcode.isEmpty
          ? null
          : await (_db.select(_db.products)..where(
                  (p) =>
                      p.businessId.equals(actor.businessId) &
                      p.barcode.equals(barcode),
                ))
                .getSingleOrNull();
      if (sameCode != null && sameCode.id != productId) {
        throw const AppError('Já existe um produto com este código interno.');
      }
      if (sameBarcode != null && sameBarcode.id != productId) {
        throw const AppError('Já existe um produto com este código de barras.');
      }
      String? categoryId;
      if (category.isNotEmpty) {
        final existing =
            await (_db.select(_db.productCategories)..where(
                  (c) =>
                      c.businessId.equals(actor.businessId) &
                      c.nameKey.equals(category.toLowerCase()),
                ))
                .getSingleOrNull();
        categoryId = existing?.id ?? _uuid.v4();
        if (existing == null) {
          await _db
              .into(_db.productCategories)
              .insert(
                ProductCategoriesCompanion.insert(
                  id: categoryId,
                  businessId: actor.businessId,
                  name: category,
                  nameKey: category.toLowerCase(),
                ),
              );
        }
      }
      final revision = (old?.revision ?? 0) + 1;
      if (old == null) {
        await _db
            .into(_db.products)
            .insert(
              ProductsCompanion.insert(
                id: productId,
                businessId: actor.businessId,
                name: name,
                categoryId: Value(categoryId),
                code: Value(code.isEmpty ? null : code),
                barcode: Value(barcode.isEmpty ? null : barcode),
                description: Value(input.description.trim()),
                unit: input.unit,
                costMinor: input.costMinor,
                priceMinor: input.priceMinor,
                active: Value(input.active),
                createdAt: _now,
                updatedAt: _now,
              ),
            );
      } else {
        await (_db.update(
          _db.products,
        )..where((p) => p.id.equals(productId))).write(
          ProductsCompanion(
            name: Value(name),
            categoryId: Value(categoryId),
            code: Value(code.isEmpty ? null : code),
            barcode: Value(barcode.isEmpty ? null : barcode),
            description: Value(input.description.trim()),
            unit: Value(input.unit),
            costMinor: Value(input.costMinor),
            priceMinor: Value(input.priceMinor),
            active: Value(input.active),
            revision: Value(revision),
            updatedAt: Value(_now),
          ),
        );
      }
      if (priceChanged) {
        await _db
            .into(_db.productPriceChanges)
            .insert(
              ProductPriceChangesCompanion.insert(
                id: _uuid.v4(),
                productId: productId,
                userId: actor.id,
                revision: revision,
                oldCostMinor: Value(old?.costMinor),
                oldPriceMinor: Value(old?.priceMinor),
                costMinor: input.costMinor,
                priceMinor: input.priceMinor,
                reason: old == null
                    ? 'Criação do produto'
                    : input.reason.trim(),
                createdAt: _now,
              ),
            );
      }
      await _record(
        actor.businessId,
        actor.id,
        old == null ? 'product.created' : 'product.updated',
        productId,
        {
          'before': old?.toJson(),
          'after': {
            'name': name,
            'category': category,
            'code': code,
            'barcode': barcode,
            'description': input.description.trim(),
            'unit': input.unit,
            'costMinor': input.costMinor,
            'priceMinor': input.priceMinor,
            'active': input.active,
            'revision': revision,
          },
          'reason': input.reason.trim(),
        },
      );
      if (input.photo != null ||
          input.minimum != null ||
          input.margin != null) {
        if ((input.photo?.length ?? 0) > 4000000 ||
            (input.minimum ?? 0) < 0 ||
            (input.margin ?? 500) < 0 ||
            (input.margin ?? 500) >= 10000) {
          throw const AppError(
            'Verifique a fotografia, a quantidade para o aviso e a percentagem de lucro.',
          );
        }
        await _put(actor, 'product_meta', {
          'product': productId,
          'photo': input.photo ?? '',
          'minimum': input.minimum ?? 0,
          'margin': input.margin ?? 500,
        }, id: 'meta:$productId');
      }
    });
    if (refreshAfter) await refresh();
    return productId;
  }
}
