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
    this.barcodes,
    this.description = '',
    this.unit = 'unit',
    this.active = true,
    this.reason = '',
    this.photo,
    this.minimum,
    this.margin,
    this.initialQuantity = 0,
    this.supplier,
    this.notes,
  });
  final List<String>? barcodes;
  final String? id;
  final int? expectedRevision;
  final String name, category, code, barcode, description, unit, reason;
  final int costMinor, priceMinor;
  final bool active;
  final String? photo, supplier, notes;
  final int initialQuantity;
  final int? minimum, margin;
}

class CatalogItem {
  const CatalogItem(this.product, this.category, [this.metadata = const {}]);
  final Product product;
  final String category;
  final Json metadata;
  Set<String> get barcodes => {
    if (product.barcode?.isNotEmpty == true) product.barcode!,
    ...((metadata['barcodes'] as List?) ?? const []).cast<String>(),
  };
  bool matchesBarcode(String code) => barcodes.contains(code.trim());
}

extension ProductOperations on FoundationService {
  Future<List<Json>> categories() => _serial(() async {
    await _requireCommercial(null);
    return _rows(
      "SELECT id,name FROM product_categories WHERE business_id=? AND name_key NOT LIKE 'deleted:%' ORDER BY name",
      [business!.id],
    );
  });
  Future<void> deleteCategory(String id, String reason) =>
      _operation(Capability.products, (actor, store) async {
        requireAdministrator(actor);
        FoundationService.requiredText(reason, 'Motivo');
        final rows = await _rows(
          'SELECT * FROM product_categories WHERE id=? AND business_id=?',
          [id, actor.businessId],
        );
        if (rows.isEmpty) throw const AppError('Categoria não encontrada.');
        await _exec(
          'UPDATE products SET category_id=NULL, revision=revision+1 WHERE category_id=?',
          [id],
        );
        await _exec('UPDATE product_categories SET name_key=? WHERE id=?', [
          'deleted:$id',
          id,
        ]);
        await _record(actor.businessId, actor.id, 'category.deleted', id, {
          'reason': reason,
          'before': rows.single,
        });
      });
  Future<void> saveCategory(String name, {String? id}) => _operation(
    Capability.products,
    (actor, store) async {
      final clean = FoundationService.requiredText(
        name,
        'Nome da categoria',
      ).trim();
      if (clean.toLowerCase().startsWith('deleted:')) {
        throw const AppError('Nome de categoria reservado.');
      }
      if (clean.length > 80) throw const AppError('Use até 80 caracteres.');
      final existing = await _rows(
        'SELECT id FROM product_categories WHERE business_id=? AND name_key=?',
        [business!.id, clean.toLowerCase()],
      );
      if (existing.isNotEmpty && existing.single['id'] != id) {
        throw const AppError('Já existe esta categoria.');
      }
      final key = id ?? _uuid.v4();
      if (id == null) {
        await _exec(
          'INSERT INTO product_categories(id,business_id,name,name_key) VALUES(?,?,?,?)',
          [key, business!.id, clean, clean.toLowerCase()],
        );
      } else {
        if ((await _rows(
          'SELECT id FROM product_categories WHERE id=? AND business_id=?',
          [id, business!.id],
        )).isEmpty) {
          throw const AppError('Categoria não encontrada.');
        }
        await _exec(
          'UPDATE product_categories SET name=?,name_key=? WHERE id=? AND business_id=?',
          [clean, clean.toLowerCase(), id, business!.id],
        );
      }
      await _record(actor.businessId, actor.id, 'category.saved', key, {
        'name': clean,
      });
    },
  );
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
          (p) => CatalogItem(
            p.copyWith(
              unit: label(extras[p.id] ?? {}, 'unit').isEmpty
                  ? p.unit
                  : label(extras[p.id] ?? {}, 'unit'),
            ),
            names[p.categoryId] ?? '',
            extras[p.id] ?? {},
          ),
        )
        .where(
          (item) =>
              '${item.product.name} ${item.product.code ?? ''} ${item.barcodes.join(' ')} ${item.category}'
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
    final category = input.category.trim(),
        code = input.code.trim().toUpperCase(),
        barcode = input.barcode.trim();
    if (category.toLowerCase().startsWith('deleted:')) {
      throw const AppError('Nome de categoria reservado.');
    }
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
      await _unit(input.unit);
      final old =
          await (_db.select(_db.products)..where(
                (p) =>
                    p.id.equals(productId) &
                    p.businessId.equals(actor.businessId),
              ))
              .getSingleOrNull();
      if ((old == null && !input.active) ||
          (old != null && old.active != input.active)) {
        requireAdministrator(actor);
      }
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
      final previousMeta = await _rows(
        'SELECT data FROM business_records WHERE id=?',
        ['meta:$productId'],
      );
      final previousCodes = previousMeta.isEmpty
          ? const <String>[]
          : ((jsonDecode(previousMeta.single['data'] as String)['barcodes']
                        as List?) ??
                    const [])
                .cast<String>();
      final allCodes = <String>{
        if (barcode.isNotEmpty) barcode,
        ...(input.barcodes ?? previousCodes),
      };
      await _validateBarcodes(productId, allCodes);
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
                unit: productUnits.containsKey(input.unit)
                    ? input.unit
                    : 'unit',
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
            unit: Value(
              productUnits.containsKey(input.unit) ? input.unit : 'unit',
            ),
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
      final metaRows = await _rows(
        "SELECT data FROM business_records WHERE id=?",
        ['meta:$productId'],
      );
      final metadata = metaRows.isEmpty
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(
              jsonDecode(metaRows.single['data'] as String) as Map,
            );
      final oldUnit = label(metadata, 'unit').isEmpty
          ? old?.unit
          : label(metadata, 'unit');
      if (old != null &&
          oldUnit != input.unit &&
          (await _rows(
            'SELECT id FROM stock_movements WHERE product_id=? LIMIT 1',
            [productId],
          )).isNotEmpty) {
        throw const AppError(
          'Este produto já tem movimentos. Mantenha a unidade de registo e use a conversão ao vender.',
        );
      }
      if ((input.photo?.length ?? 0) > 4000000 ||
          (input.minimum ?? 0) < 0 ||
          (input.margin ?? 500) < 0 ||
          (input.margin ?? 500) >= 10000) {
        throw const AppError(
          'Verifique a fotografia, a quantidade mínima e a margem.',
        );
      }
      if (input.supplier != null && input.supplier!.isNotEmpty) {
        await _recordById(input.supplier!, 'contact');
      }
      if (input.initialQuantity < 0 ||
          (old != null && input.initialQuantity != 0)) {
        throw const AppError(
          'Use Adicionar stock para alterar a quantidade de um produto existente.',
        );
      }
      if (old == null && input.initialQuantity > 0) {
        await _require(Capability.inventory);
        final store = await _store();
        convertMeasure(
          input.initialQuantity,
          await _unit(input.unit),
          await _unit(input.unit),
        );
        final value = proportional(
          input.costMinor,
          input.initialQuantity,
          1000,
        );
        final record = await _put(actor, 'adjustment', {
          'product': productId,
          'kind': 'initial',
          'quantity': input.initialQuantity,
          'reason': 'Quantidade inicial',
          'value': value,
        }, store: store);
        await _move(
          actor,
          store,
          productId,
          input.initialQuantity,
          value,
          record,
          'initial',
        );
      }
      await _put(actor, 'product_meta', {
        ...metadata,
        'product': productId,
        'barcodes': allCodes.toList(),
        'unit': input.unit,
        'photo': input.photo ?? metadata['photo'] ?? '',
        'minimum': input.minimum ?? metadata['minimum'] ?? 0,
        'margin': input.margin ?? metadata['margin'] ?? 500,
        'supplier': input.supplier ?? metadata['supplier'] ?? '',
        'notes': input.notes ?? metadata['notes'] ?? '',
      }, id: 'meta:$productId');
    });
    if (refreshAfter) await refresh();
    return productId;
  }
}
