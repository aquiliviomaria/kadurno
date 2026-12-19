part of '../foundation/foundation_service.dart';

extension DebtOperations on FoundationService {
  Future<BusinessRecord> debtSource(String id) => _serial(() async {
    await _require(Capability.finance);
    final debt = await _recordById(id, 'debt');
    final rows = await _rows(
      """SELECT r.*, a.name AS author, e.name AS store_name
      FROM business_records r JOIN accounts a ON a.id=r.user_id
      LEFT JOIN establishments e ON e.id=r.store_id WHERE r.id=? AND r.business_id=?""",
      [debt.text('source'), business!.id],
    );
    if (rows.isEmpty) {
      throw const AppError('O registo de origem não foi encontrado.');
    }
    final r = BusinessRecord.from(rows.single);
    await _require(_readPermission(r.kind));
    return BusinessRecord(
      r.id,
      r.kind,
      r.storeId,
      {
        ...r.data,
        'author': rows.single['author'],
        'storeName': rows.single['store_name'],
        'originalTotal': switch (r.kind) {
          'sale' || 'purchase' || 'manual_debt' => r.number('total'),
          'flock_event' || 'finance_entry' => r.number('value'),
          _ => r.data['initialCost'] ?? debt.number('total'),
        },
        'originalPaid': r.number('paid'),
        if (r.kind == 'flock_event')
          'flockName': (await _recordById(
            r.text('flock'),
            'flock',
          )).text('name'),
        if (r.kind == 'purchase')
          'productName': (await _product(r.text('product'))).name,
      },
      r.revision,
      r.createdAt,
    );
  });
  Future<String> registerDebt({
    required String contact,
    required String description,
    required int total,
    int paid = 0,
    String origin = 'other',
    String due = '',
    String date = '',
    String notes = '',
    String direction = 'receive',
  }) => _operation(Capability.finance, (actor, store) async {
    Money(total);
    Money(paid);
    _date(due);
    _date(date);
    if (total <= 0 ||
        paid > total ||
        !['shop', 'poultry', 'other'].contains(origin) ||
        !['receive', 'pay'].contains(direction)) {
      throw const AppError('Verifique o valor, a origem e o pagamento.');
    }
    FoundationService.requiredText(description, 'Descrição');
    await _recordById(contact, 'contact');
    final source = await _put(actor, 'manual_debt', {
      'description': description,
      'total': total,
      'paid': paid,
      'origin': origin,
      'notes': notes,
      'date': date,
    }, store: store);
    return _put(actor, 'debt', {
      'source': source,
      'contact': contact,
      'description': description,
      'total': total,
      'paid': paid,
      'origin': origin,
      'notes': notes,
      'date': date.isEmpty ? _now.toIso8601String().substring(0, 10) : date,
      'due': due,
      'direction': direction,
    }, store: store);
  });
  Future<List<BusinessRecord>> generalDebts() => _serial(() async {
    await _require(Capability.finance);
    final rows = await _rows(
      """SELECT d.*, src.kind AS source_kind, src.data AS source_data, e.name AS store_name,
      (SELECT a.name FROM audit_logs log JOIN accounts a ON a.id=log.user_id WHERE log.entity_id=d.id AND log.action='debt.created' ORDER BY log.created_at LIMIT 1) AS author
      FROM business_records d JOIN business_records src ON src.id=json_extract(d.data,'\$.source')
      LEFT JOIN establishments e ON e.id=d.store_id WHERE d.business_id=? AND d.kind='debt' AND COALESCE(json_extract(d.data,'\$.deleted'),0)=0 ORDER BY d.created_at DESC""",
      [business!.id],
    );
    return rows.map((raw) {
      final r = BusinessRecord.from(raw);
      final source = label(raw, 'source_kind');
      final origin = r.text('origin').isNotEmpty
          ? r.text('origin')
          : ['sale', 'purchase'].contains(source)
          ? 'shop'
          : ['flock', 'flock_event'].contains(source)
          ? 'poultry'
          : 'other';
      return BusinessRecord(
        r.id,
        r.kind,
        r.storeId,
        {
          ...r.data,
          'origin': origin,
          'storeName': raw['store_name'],
          'user': raw['author'] ?? '',
          'loan':
              source == 'finance_entry' &&
              jsonDecode(raw['source_data'] as String)['kind'] == 'loan',
        },
        r.revision,
        r.createdAt,
      );
    }).toList();
  });
  Future<List<BusinessRecord>> debtHistory(String debt) => _serial(() async {
    await _require(Capability.finance);
    await _recordById(debt, 'debt');
    final rows = await _rows(
      """SELECT r.*,a.name AS author FROM business_records r JOIN accounts a ON a.id=r.user_id
      WHERE r.business_id=? AND r.kind='debt_payment' AND json_extract(r.data,'\$.debt')=? ORDER BY r.created_at""",
      [business!.id, debt],
    );
    return rows.map((raw) {
      final r = BusinessRecord.from(raw);
      return BusinessRecord(
        r.id,
        r.kind,
        r.storeId,
        {...r.data, 'user': raw['author']},
        r.revision,
        r.createdAt,
      );
    }).toList();
  });
}
