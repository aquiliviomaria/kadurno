part of '../foundation/foundation_service.dart';

extension PoultryOperations on FoundationService {
  Future<MeasureUnit> _resourceUnit(BusinessRecord r) async {
    if (r.text('unit').isNotEmpty) return _unit(r.text('unit'));
    if (r.text('product').isNotEmpty) {
      return _unit((await _product(r.text('product'))).unit);
    }
    return _unit(r.text('type') == 'treatment' ? 'ml' : 'kg');
  }

  Future<List<BusinessRecord>> resources() => _serial(() async {
    await _require(Capability.poultry);
    final rows = await _rows(
      "SELECT * FROM business_records WHERE business_id=? AND kind='resource' ORDER BY created_at DESC",
      [business!.id],
    );
    final result = <BusinessRecord>[];
    for (final raw in rows) {
      final r = BusinessRecord.from(raw);
      if (r.data['deleted'] == true) continue;
      result.add(
        BusinessRecord(
          r.id,
          r.kind,
          r.storeId,
          {...r.data, 'unit': (await _resourceUnit(r)).id},
          r.revision,
          r.createdAt,
        ),
      );
    }
    return result;
  });
  Future<BusinessRecord?> _resourceStock(String resource, String store) async {
    final rows = await _rows(
      'SELECT * FROM business_records WHERE id=? AND business_id=?',
      ['resource-stock:$store:$resource', business!.id],
    );
    return rows.isEmpty ? null : BusinessRecord.from(rows.single);
  }

  Future<String> purchaseResource({
    required String resource,
    required int quantity,
    required String unit,
    required int total,
    String method = 'cash',
  }) => _operation(Capability.poultry, (actor, store) async {
    final item = await _recordById(resource, 'resource');
    final target = await _resourceUnit(item);
    final qty = convertMeasure(quantity, await _unit(unit), target);
    if (qty <= 0) {
      throw const AppError('Indique uma quantidade maior que zero.');
    }
    Money(total);
    final stock = await _resourceStock(resource, store);
    final next = (stock?.number('quantity') ?? 0) + qty;
    final value = (stock?.number('value') ?? 0) + total;
    Money(next);
    Money(value);
    final id = await _put(actor, 'resource_purchase', {
      'resource': resource,
      'quantity': qty,
      'unit': target.id,
      'total': total,
      'user': actor.name,
    }, store: store);
    await _put(
      actor,
      'resource_stock',
      {'resource': resource, 'quantity': next, 'value': value},
      id: 'resource-stock:$store:$resource',
      store: store,
      revision: stock?.revision,
    );
    await _ledger(
      actor,
      store,
      id,
      'resource_purchase',
      method: method,
      cash: -total,
    );
    return id;
  });

  Future<int> _consumeResource(
    Account actor,
    String store,
    BusinessRecord item,
    int qty,
  ) async {
    final stock = await _resourceStock(item.id, store);
    final available = stock?.number('quantity') ?? 0;
    if (qty <= 0 || qty > available) {
      throw const AppError(
        'Stock avícola insuficiente. Adicione stock em Alimentação ou Medicamentos.',
      );
    }
    final unit = await _resourceUnit(item);
    convertMeasure(qty, unit, unit);
    final cost = proportional(stock!.number('value'), qty, available);
    await _put(
      actor,
      'resource_stock',
      {
        'resource': item.id,
        'quantity': available - qty,
        'value': stock.number('value') - cost,
      },
      id: stock.id,
      store: store,
      revision: stock.revision,
    );
    return cost;
  }

  Future<void> addFlockPhoto(
    String flockId,
    String photo, {
    String note = '',
  }) => _operation(Capability.poultry, (actor, store) async {
    final flock = await _recordById(flockId, 'flock');
    if (flock.storeId != store) {
      throw const AppError('Lote de outro estabelecimento.');
    }
    if (photo.isEmpty || photo.length > 4000000) {
      throw const AppError('Escolha uma fotografia válida.');
    }
    await _put(actor, 'flock_photo', {
      'flock': flockId,
      'photo': photo,
      'note': note,
      'date': _now.toIso8601String(),
      'user': actor.name,
    }, store: store);
  });
}
