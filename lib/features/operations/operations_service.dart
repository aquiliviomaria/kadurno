part of '../foundation/foundation_service.dart';

typedef Json = Map<String, dynamic>;

int amount(Json data, String key) => (data[key] as num?)?.toInt() ?? 0;
String label(Json data, String key) => data[key]?.toString() ?? '';

int quantity(String input) {
  final value = input.trim().replaceAll(',', '.');
  if (!RegExp(r'^\d{1,9}(\.\d{1,3})?$').hasMatch(value)) {
    throw const AppError('Use uma quantidade com até 3 casas decimais.');
  }
  final parts = value.split('.');
  return int.parse(parts[0]) * 1000 +
      (parts.length == 1 ? 0 : int.parse(parts[1].padRight(3, '0')));
}

String quantityText(int milli) => milli < 0
    ? '-${quantityText(-milli)}'
    : (milli % 1000 == 0)
    ? '${milli ~/ 1000}'
    : '${milli ~/ 1000},${(milli % 1000).toString().padLeft(3, '0')}'
          .replaceFirst(RegExp(r'0+$'), '');
int proportional(int value, int numerator, int denominator) {
  if (value < 0 || numerator < 0 || denominator <= 0) {
    throw const AppError('Valor inválido.');
  }
  final result =
      (BigInt.from(value) * BigInt.from(numerator) +
          BigInt.from(denominator ~/ 2)) ~/
      BigInt.from(denominator);
  if (result > BigInt.from(Money.maxMinor)) {
    throw const AppError('Valor demasiado elevado.');
  }
  return result.toInt();
}

class BusinessRecord {
  BusinessRecord(
    this.id,
    this.kind,
    this.storeId,
    this.data,
    this.revision,
    this.createdAt,
  );
  factory BusinessRecord.from(Json row) => BusinessRecord(
    row['id'] as String,
    row['kind'] as String,
    row['store_id'] as String?,
    Map<String, dynamic>.from(jsonDecode(row['data'] as String) as Map),
    row['revision'] as int,
    DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int, isUtc: true),
  );
  final String id, kind;
  final String? storeId;
  final Json data;
  final int revision;
  final DateTime createdAt;
  int number(String key) => amount(data, key);
  String text(String key) => label(data, key);
  bool get isClosedFlock =>
      kind == 'flock' && (data['closed'] == true || number('alive') == 0);
}

class SaleLine {
  const SaleLine(this.productId, this.quantity, {this.unitPrice});
  final String productId;
  final int quantity;
  final int? unitPrice;
}

class SalePayment {
  const SalePayment(this.method, this.amount);
  final String method;
  final int amount;
}

const paymentMethods = {
  'cash': 'Dinheiro',
  'mpesa': 'M-Pesa',
  'emola': 'e-Mola',
  'bank': 'Transferência',
};
const expenseTypes = {
  'fixed': 'Fixa',
  'variable': 'Variável',
  'extra': 'Extraordinária',
};

extension BusinessOperations on FoundationService {
  Future<List<Json>> _rows(String sql, [List<Object> args = const []]) async =>
      (await _db
              .customSelect(
                sql,
                variables: args
                    .map(
                      (v) => v is int
                          ? Variable<int>(v)
                          : Variable<String>(v as String),
                    )
                    .toList(),
              )
              .get())
          .map((r) => Map<String, dynamic>.from(r.data))
          .toList();
  Future<void> _exec(String sql, List<Object?> args) =>
      _db.customStatement(sql, args);
  Future<BusinessRecord> _recordById(String id, [String? kind]) async {
    final rows = await _rows(
      'SELECT * FROM business_records WHERE id = ? AND business_id = ?',
      [id, business!.id],
    );
    if (rows.isEmpty || (kind != null && rows.single['kind'] != kind)) {
      throw const AppError('Registo não encontrado.');
    }
    return BusinessRecord.from(rows.single);
  }

  Future<String> _store() async {
    final id = selectedEstablishmentId;
    if (id == null) {
      throw const AppError('Seleccione um estabelecimento activo.');
    }
    final row = await (_db.select(
      _db.establishments,
    )..where((e) => e.id.equals(id) & e.active.equals(true))).getSingleOrNull();
    if (row == null || row.businessId != business!.id) {
      throw const AppError('Estabelecimento indisponível.');
    }
    return id;
  }

  Future<T> _operation<T>(
    Capability? permission,
    Future<T> Function(Account, String) action,
  ) => _serial(() async {
    final generation = _sessionGeneration;
    final result = await _db.transaction(() async {
      final actor = await _require(permission);
      final store = await _store();
      if (permission == Capability.poultry && !business!.poultry) {
        throw const AppError('Active o módulo avícola nas Definições.');
      }
      if (permission == Capability.inventory &&
          !business!.commercial &&
          !business!.poultry) {
        throw const AppError(
          'Active a loja ou a criação de frangos nas definições.',
        );
      }
      if (permission == Capability.sales && !business!.commercial) {
        throw const AppError('Active o módulo comercial nas Definições.');
      }
      if (permission == Capability.finance && !business!.finance) {
        throw const AppError('Active o módulo financeiro nas Definições.');
      }
      final value = await action(actor, store);
      if (generation != _sessionGeneration) {
        throw const AppError('A sessão terminou. A operação foi cancelada.');
      }
      return value;
    });
    await refresh();
    return result;
  });
  Future<String> _put(
    Account actor,
    String kind,
    Json data, {
    String? store,
    String? id,
    int? revision,
  }) async {
    final key = id ?? _uuid.v4();
    BusinessRecord? old;
    if (id != null) {
      final existing = await _rows(
        'SELECT * FROM business_records WHERE id = ?',
        [id],
      );
      if (existing.isNotEmpty) old = BusinessRecord.from(existing.single);
      if (old?.data['deleted'] == true) {
        throw const AppError('Este registo foi apagado.');
      }
      if (old != null &&
          (old.kind != kind ||
              (revision != null && old.revision != revision))) {
        throw const AppError(
          'Este registo mudou. Actualize a lista antes de editar.',
        );
      }
    }
    final time = _now.millisecondsSinceEpoch;
    if (old == null) {
      await _exec(
        'INSERT INTO business_records(id,business_id,store_id,kind,data,created_at,updated_at,user_id) VALUES(?,?,?,?,?,?,?,?)',
        [
          key,
          actor.businessId,
          store,
          kind,
          jsonEncode(data),
          time,
          time,
          actor.id,
        ],
      );
    } else {
      await _exec(
        'UPDATE business_records SET data=?, revision=revision+1, updated_at=?, user_id=? WHERE id=?',
        [jsonEncode(data), time, actor.id, key],
      );
    }
    Json auditData(Json value) => {...value}..remove('photo');
    await _record(
      actor.businessId,
      actor.id,
      '$kind.${old == null ? 'created' : 'updated'}',
      key,
      {
        'before': old == null ? null : auditData(old.data),
        'after': auditData(data),
      },
    );
    return key;
  }

  Future<List<BusinessRecord>> records(String kind, {bool allStores = false}) =>
      _serial(() async {
        final generation = _sessionGeneration;
        await _require(_readPermission(kind));
        final rows = await _rows(
          'SELECT * FROM business_records WHERE kind=? AND business_id=? ORDER BY created_at DESC',
          [kind, business!.id],
        );
        if (generation != _sessionGeneration) {
          throw const AppError('A sessão terminou.');
        }
        return rows
            .map(BusinessRecord.from)
            .where(
              (r) =>
                  r.data['deleted'] != true &&
                  (allStores ||
                      r.storeId == null ||
                      r.storeId == selectedEstablishmentId),
            )
            .toList();
      });
  Capability? _readPermission(String kind) => switch (kind) {
    'contact' || 'product_meta' || 'settings' || 'pricing_calculation' => null,
    'sale' => Capability.sales,
    'purchase' || 'adjustment' || 'stock_intake' => Capability.inventory,
    'flock' ||
    'flock_event' ||
    'flock_photo' ||
    'resource_stock' ||
    'resource_purchase' ||
    'resource' ||
    'task' ||
    'equipment' => Capability.poultry,
    _ => Capability.finance,
  };

  Future<String> saveContact({
    String? id,
    int? revision,
    required String name,
    String phone = '',
    String type = 'customer',
    String notes = '',
    String? alternatePhone,
    String? address,
  }) => _operation(null, (actor, store) async {
    if (!['customer', 'supplier', 'both', 'other'].contains(type)) {
      throw const AppError('Tipo inválido.');
    }
    final existing = id == null ? null : await _recordById(id, 'contact');
    if (existing?.data['deleted'] == true) {
      throw const AppError('O contacto foi apagado.');
    }
    return _put(
      actor,
      'contact',
      {
        'name': FoundationService.requiredText(name, 'Nome'),
        'phone': normalizePhone(phone),
        'alternatePhone': alternatePhone == null
            ? existing?.text('alternatePhone') ?? ''
            : normalizePhone(alternatePhone),
        'address': address?.trim() ?? existing?.text('address') ?? '',
        'type': type,
        'notes': notes.trim(),
      },
      id: id,
      revision: revision,
    );
  });

  Future<void> saveProductMeta(
    String productId, {
    int minimum = 0,
    String photo = '',
    int margin = 500,
  }) => _operation(Capability.products, (actor, store) async {
    await _product(productId);
    if (minimum < 0 ||
        margin < 0 ||
        margin >= 10000 ||
        photo.length > 4000000) {
      throw const AppError('Dados do produto inválidos.');
    }
    final oldMeta = await _rows(
      "SELECT data FROM business_records WHERE id=?",
      ['meta:$productId'],
    );
    await _put(actor, 'product_meta', {
      if (oldMeta.isNotEmpty)
        ...Map<String, dynamic>.from(
          jsonDecode(oldMeta.single['data'] as String) as Map,
        ),
      'product': productId,
      'minimum': minimum,
      'photo': photo,
      'margin': margin,
    }, id: 'meta:$productId');
  });
  Future<void> saveDefaultMargin(int basisPoints) =>
      _operation(Capability.settings, (actor, store) async {
        if (basisPoints < 0 || basisPoints >= 10000) {
          throw const AppError('Margem entre 0% e menos de 100%.');
        }
        await _put(actor, 'settings', {
          'margin': basisPoints,
        }, id: 'settings:${actor.businessId}');
      });
  Future<Product> _product(String id) async {
    final p =
        await (_db.select(_db.products)..where(
              (p) => p.id.equals(id) & p.businessId.equals(business!.id),
            ))
            .getSingleOrNull();
    if (p == null) throw const AppError('Produto não encontrado.');
    final meta = await _rows("SELECT data FROM business_records WHERE id=?", [
      'meta:$id',
    ]);
    final unit = meta.isEmpty
        ? ''
        : label(
            Map<String, dynamic>.from(
              jsonDecode(meta.single['data'] as String) as Map,
            ),
            'unit',
          );
    return unit.isEmpty ? p : p.copyWith(unit: unit);
  }

  Future<List<Json>> stock() => _serial(() async {
    await _require(null);
    return _rows(
      '''SELECT p.id, p.name, (SELECT c.name FROM product_categories c WHERE c.id=p.category_id) AS category, COALESCE((SELECT json_extract(m.data,'\$.unit') FROM business_records m WHERE m.id='meta:'||p.id),p.unit) AS unit, p.active, p.price_minor, p.cost_minor,
      COALESCE(s.quantity,0) AS quantity, COALESCE(s.value_minor,0) AS value_minor,
      (SELECT MIN(expires) FROM stock_batches b WHERE b.product_id=p.id AND b.store_id=? AND b.remaining>0) AS expires
      FROM products p LEFT JOIN stock_balances s ON s.product_id=p.id AND s.store_id=?
      WHERE p.business_id=? ORDER BY p.name''',
      [await _store(), await _store(), business!.id],
    );
  });
  Future<List<Json>> stockMovements() => _serial(() async {
    await _require(Capability.inventory);
    return _rows(
      """SELECT m.*, p.name, COALESCE(json_extract(meta.data,'\$.unit'),p.unit) AS unit, a.name AS author
      FROM stock_movements m JOIN products p ON p.id=m.product_id JOIN accounts a ON a.id=m.user_id
      LEFT JOIN business_records meta ON meta.id='meta:'||p.id
      WHERE m.store_id=? AND p.business_id=? ORDER BY m.created_at DESC""",
      [await _store(), business!.id],
    );
  });
  Future<Json> _balance(String product, String store) async {
    final rows = await _rows(
      'SELECT * FROM stock_balances WHERE product_id=? AND store_id=?',
      [product, store],
    );
    return rows.isEmpty ? {'quantity': 0, 'value_minor': 0} : rows.single;
  }

  Future<void> _move(
    Account actor,
    String store,
    String product,
    int qty,
    int value,
    String record,
    String kind, {
    String? expires,
    String batch = '',
    bool allowExpired = false,
  }) async {
    final balance = await _balance(product, store);
    final nextQty = amount(balance, 'quantity') + qty,
        nextValue = amount(balance, 'value_minor') + value;
    if (nextQty < 0 ||
        nextValue < 0 ||
        nextQty > Money.maxMinor ||
        nextValue > Money.maxMinor) {
      throw const AppError(
        'A quantidade ou o valor não permitem esta operação.',
      );
    }
    if (qty > 0) {
      await _exec(
        'INSERT INTO stock_batches(id,store_id,product_id,remaining,expires,label,created_at) VALUES(?,?,?,?,?,?,?)',
        [
          _uuid.v4(),
          store,
          product,
          qty,
          expires,
          batch,
          _now.millisecondsSinceEpoch,
        ],
      );
    } else if (qty < 0) {
      var remaining = -qty;
      final batches = await _rows(
        'SELECT * FROM stock_batches WHERE product_id=? AND store_id=? AND remaining>0 ORDER BY expires IS NULL, expires, created_at',
        [product, store],
      );
      for (final b in batches) {
        if (!allowExpired &&
            b['expires'] != null &&
            (b['expires'] as String).compareTo(
                  _now.toLocal().toIso8601String().substring(0, 10),
                ) <
                0) {
          continue;
        }
        final take = remaining < amount(b, 'remaining')
            ? remaining
            : amount(b, 'remaining');
        await _exec(
          'UPDATE stock_batches SET remaining=remaining-? WHERE id=?',
          [take, b['id']],
        );
        remaining -= take;
        if (remaining == 0) break;
      }
      if (remaining > 0) {
        throw const AppError(
          'Não há quantidade suficiente. Verifique também as validades.',
        );
      }
    }
    await _exec(
      'INSERT INTO stock_balances(store_id,product_id,quantity,value_minor) VALUES(?,?,?,?) ON CONFLICT(store_id,product_id) DO UPDATE SET quantity=excluded.quantity,value_minor=excluded.value_minor',
      [store, product, nextQty, nextValue],
    );
    await _exec(
      'INSERT INTO stock_movements(id,store_id,product_id,record_id,user_id,kind,quantity,value_minor,created_at) VALUES(?,?,?,?,?,?,?,?,?)',
      [
        _uuid.v4(),
        store,
        product,
        record,
        actor.id,
        kind,
        qty,
        value,
        _now.millisecondsSinceEpoch,
      ],
    );
  }

  Future<int> _takeCost(String product, String store, int qty) async {
    final b = await _balance(product, store), available = amount(b, 'quantity');
    if (qty <= 0 || qty > available) {
      throw const AppError('Não há quantidade suficiente.');
    }
    return proportional(amount(b, 'value_minor'), qty, available);
  }

  Future<void> _ledger(
    Account actor,
    String store,
    String record,
    String kind, {
    String method = 'cash',
    int cash = 0,
    int revenue = 0,
    int cogs = 0,
    int expense = 0,
  }) async {
    if (!paymentMethods.containsKey(method)) {
      throw const AppError('Forma de pagamento inválida.');
    }
    for (final v in [cash, revenue, cogs, expense]) {
      Money(v.abs());
    }
    var poultry = [
      'chicks',
      'flock_cost',
      'flock_sale',
      'death',
      'other_out',
      'flock_in',
      'resource_purchase',
    ].contains(kind);
    if (kind == 'debt_payment') {
      final payment = await _recordById(record, 'debt_payment');
      final debt = await _recordById(payment.text('debt'), 'debt');
      final sources = await _rows(
        'SELECT kind FROM business_records WHERE id=?',
        [debt.text('source')],
      );
      poultry =
          debt.text('origin') == 'poultry' ||
          [
            'flock',
            'flock_event',
            'resource_purchase',
          ].contains(sources.firstOrNull?['kind']);
    }
    final sessions = poultry
        ? <Json>[]
        : await _rows(
            "SELECT id FROM business_records WHERE kind='cash_session' AND store_id=? AND json_extract(data,'\$.closed')=0",
            [store],
          );
    await _exec(
      'INSERT INTO business_ledger(id,store_id,record_id,user_id,kind,method,cash_minor,revenue_minor,cogs_minor,expense_minor,session_id,created_at) VALUES(?,?,?,?,?,?,?,?,?,?,?,?)',
      [
        _uuid.v4(),
        store,
        record,
        actor.id,
        kind,
        method,
        cash,
        revenue,
        cogs,
        expense,
        sessions.firstOrNull?['id'],
        _now.millisecondsSinceEpoch,
      ],
    );
  }

  Future<String?> _debt(
    Account actor,
    String store,
    String source,
    String contact,
    int total,
    int paid, {
    String direction = 'receive',
    String due = '',
    String description = '',
  }) async {
    if (paid < 0 || paid > total) throw const AppError('Pagamento inválido.');
    if (total == paid) return null;
    await _recordById(contact, 'contact');
    _date(due);
    return _put(actor, 'debt', {
      'source': source,
      'contact': contact,
      'total': total,
      'paid': paid,
      'direction': direction,
      'due': due,
      'description': description,
    }, store: store);
  }

  void _date(String date) {
    if (date.isEmpty) return;
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) ||
        DateTime.tryParse(date)?.toIso8601String().substring(0, 10) != date) {
      throw const AppError('Use uma data válida no formato AAAA-MM-DD.');
    }
  }

  Future<String> purchase({
    required String productId,
    required int quantity,
    required int total,
    required int paid,
    String supplier = '',
    String due = '',
    String expires = '',
    String batch = '',
    int transport = 0,
    int discount = 0,
    String method = 'cash',
  }) => _operation(
    Capability.inventory,
    (actor, store) => _purchase(
      actor,
      store,
      productId: productId,
      quantity: quantity,
      total: total,
      paid: paid,
      supplier: supplier,
      due: due,
      expires: expires,
      batch: batch,
      transport: transport,
      discount: discount,
      method: method,
    ),
  );
  Future<String> _purchase(
    Account actor,
    String store, {
    required String productId,
    required int quantity,
    required int total,
    required int paid,
    String supplier = '',
    String due = '',
    String expires = '',
    String batch = '',
    int transport = 0,
    int discount = 0,
    String method = 'cash',
  }) async {
    final p = await _product(productId);
    if (!p.active) {
      throw const AppError('Active o produto antes de adicionar stock.');
    }
    convertMeasure(quantity, await _unit(p.unit), await _unit(p.unit));
    _date(expires);
    Money(total);
    Money(transport);
    Money(discount);
    if (discount > total) throw const AppError('Desconto superior ao custo.');
    final acquisition = total - discount + transport;
    Money(acquisition);
    if (quantity <= 0 ||
        quantity > Money.maxMinor ||
        paid < 0 ||
        paid > acquisition) {
      throw const AppError('Quantidade/pagamento inválido.');
    }
    if (supplier.isNotEmpty) await _recordById(supplier, 'contact');
    final id = await _put(actor, 'purchase', {
      'product': p.id,
      'quantity': quantity,
      'total': acquisition,
      'goods': total,
      'transport': transport,
      'discount': discount,
      'unitCost': proportional(acquisition, 1000, quantity),
      'paid': paid,
      'supplier': supplier,
      'expires': expires,
      'batch': batch,
    }, store: store);
    await _move(
      actor,
      store,
      p.id,
      quantity,
      acquisition,
      id,
      'purchase',
      expires: expires.isEmpty ? null : expires,
      batch: batch,
    );
    await _ledger(actor, store, id, 'purchase', method: method, cash: -paid);
    await _debt(
      actor,
      store,
      id,
      supplier,
      acquisition,
      paid,
      direction: 'pay',
      due: due,
      description: 'Compra de ${p.name}',
    );
    return id;
  }

  Future<String> adjustStock({
    required String productId,
    required int quantity,
    required String kind,
    required String reason,
  }) => _operation(Capability.inventory, (actor, store) async {
    final p = await _product(productId), b = await _balance(productId, store);
    FoundationService.requiredText(reason, 'Motivo');
    if (!['count', 'loss', 'family'].contains(kind) || quantity < 0) {
      throw const AppError('Movimento inválido.');
    }
    final delta = kind == 'count'
        ? quantity - amount(b, 'quantity')
        : -quantity;
    if (delta == 0) {
      throw const AppError('A quantidade contada é igual à registada.');
    }
    final value = delta < 0
        ? -await _takeCost(productId, store, -delta)
        : proportional(p.costMinor, delta, 1000);
    final id = await _put(actor, 'adjustment', {
      'product': productId,
      'quantity': delta,
      'value': value,
      'reason': reason,
      'kind': kind,
    }, store: store);
    await _move(
      actor,
      store,
      productId,
      delta,
      value,
      id,
      kind,
      allowExpired: true,
    );
    if (kind != 'family') {
      await _ledger(actor, store, id, kind, expense: -value);
    }
    return id;
  });

  Future<String> sell({
    required List<SaleLine> lines,
    required int paid,
    String method = 'cash',
    String contact = '',
    String due = '',
    int discount = 0,
    List<SalePayment>? payments,
    String? establishment,
  }) => _operation(Capability.sales, (actor, store) async {
    if (establishment != null && establishment != store) {
      throw const AppError(
        'A loja seleccionada mudou. Volte ao carrinho antes de guardar.',
      );
    }
    if (lines.isEmpty ||
        lines.length > 200 ||
        lines.map((e) => e.productId).toSet().length != lines.length) {
      throw const AppError('Seleccione produtos sem linhas repetidas.');
    }
    Money(discount);
    Money(paid);
    final saved = <Json>[];
    var gross = 0, cost = 0;
    for (final line in lines) {
      final p = await _product(line.productId);
      if (!p.active || line.quantity <= 0) {
        throw const AppError('Produto inactivo ou quantidade inválida.');
      }
      if (!(await _unit(p.unit)).fractional && line.quantity % 1000 != 0) {
        throw const AppError('Este produto vende-se por unidades inteiras.');
      }
      final price = line.unitPrice ?? p.priceMinor;
      Money(price);
      if (price != p.priceMinor && actor.role != 'ADMIN') {
        await _require(Capability.products);
      }
      final subtotal = proportional(price, line.quantity, 1000),
          cogs = await _takeCost(p.id, store, line.quantity);
      gross += subtotal;
      cost += cogs;
      saved.add({
        'product': p.id,
        'name': p.name,
        'unit': p.unit,
        'quantity': line.quantity,
        'unitPrice': price,
        'gross': subtotal,
        'cost': cogs,
        'returned': 0,
        'returnedValue': 0,
        'returnedCost': 0,
      });
    }
    if (discount > gross) throw const AppError('Desconto superior ao total.');
    final total = gross - discount;
    final parts = payments ?? [SalePayment(method, paid)];
    if (parts.isEmpty ||
        parts.length > 4 ||
        parts.map((p) => p.method).toSet().length != parts.length) {
      throw const AppError('Escolha até quatro meios de pagamento diferentes.');
    }
    var tendered = 0, cashTendered = 0;
    for (final payment in parts) {
      Money(payment.amount);
      if (!paymentMethods.containsKey(payment.method)) {
        throw const AppError('Meio de pagamento inválido.');
      }
      tendered += payment.amount;
      if (payment.method == 'cash') cashTendered += payment.amount;
    }
    Money(tendered);
    if (payments != null && paid != tendered) {
      throw const AppError('Os pagamentos não coincidem com o valor entregue.');
    }
    final change = tendered > total ? tendered - total : 0;
    if (change > cashTendered) {
      throw const AppError('O excesso só pode ser devolvido em dinheiro.');
    }
    final received = tendered - change;
    final allocations = [
      for (final p in parts)
        {
          'method': p.method,
          'tendered': p.amount,
          'amount': p.amount - (p.method == 'cash' ? change : 0),
        },
    ];
    Money(total);
    Money(cost);
    var allocated = 0, cumulativeGross = 0;
    for (var i = 0; i < saved.length; i++) {
      cumulativeGross += amount(saved[i], 'gross');
      final net =
          proportional(total, cumulativeGross, gross == 0 ? 1 : gross) -
          allocated;
      saved[i]['total'] = net;
      allocated += net;
    }
    if (contact.isNotEmpty) await _recordById(contact, 'contact');
    final id = await _put(actor, 'sale', {
      'lines': saved,
      'total': total,
      'paid': received,
      'tendered': tendered,
      'change': change,
      'payments': allocations,
      'discount': discount,
      'cost': cost,
      'method': parts.length == 1 ? parts.single.method : 'mixed',
      'contact': contact,
      'returned': 0,
      'user': actor.name,
    }, store: store);
    for (final row in saved) {
      await _move(
        actor,
        store,
        row['product'] as String,
        -amount(row, 'quantity'),
        -amount(row, 'cost'),
        id,
        'sale',
      );
    }
    for (var i = 0; i < allocations.length; i++) {
      final part = allocations[i];
      await _ledger(
        actor,
        store,
        id,
        'sale',
        method: part['method'] as String,
        cash: part['amount'] as int,
        revenue: i == 0 ? total : 0,
        cogs: i == 0 ? cost : 0,
      );
    }
    await _debt(
      actor,
      store,
      id,
      contact,
      total,
      received,
      due: due,
      description: 'Venda ${id.substring(0, 8)}',
    );
    return id;
  });

  Future<void> returnSale(
    String saleId,
    String productId,
    int qty,
    String reason, {
    bool restock = true,
    String? refundMethod,
  }) => _operation(Capability.finance, (actor, store) async {
    requireAdministrator(actor);
    FoundationService.requiredText(reason, 'Motivo');
    final sale = await _recordById(saleId, 'sale');
    if (sale.storeId != store) {
      throw const AppError('Seleccione o estabelecimento da venda.');
    }
    final lines = (sale.data['lines'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final line = lines.firstWhere(
      (l) => l['product'] == productId,
      orElse: () => throw const AppError('Produto não consta da venda.'),
    );
    final returned = amount(line, 'returned') + qty;
    if (qty <= 0 || returned > amount(line, 'quantity')) {
      throw const AppError('Quantidade superior à vendida.');
    }
    final refund =
        proportional(
          amount(line, 'total'),
          returned,
          amount(line, 'quantity'),
        ) -
        amount(line, 'returnedValue');
    final cost =
        proportional(amount(line, 'cost'), returned, amount(line, 'quantity')) -
        amount(line, 'returnedCost');
    line['returned'] = returned;
    line['returnedValue'] = amount(line, 'returnedValue') + refund;
    line['returnedCost'] = amount(line, 'returnedCost') + cost;
    final debts = await _rows(
      "SELECT * FROM business_records WHERE kind='debt' AND json_extract(data,'\$.source')=?",
      [saleId],
    );
    var credit = 0;
    if (debts.isNotEmpty) {
      final d = BusinessRecord.from(debts.single),
          outstanding = d.number('total') - d.number('paid');
      credit = outstanding < refund ? outstanding : refund;
      await _put(
        actor,
        'debt',
        {...d.data, 'total': d.number('total') - credit},
        id: d.id,
        revision: d.revision,
      );
    }
    final id = await _put(actor, 'return', {
      'sale': saleId,
      'product': productId,
      'quantity': qty,
      'refund': refund,
      'credit': credit,
      'reason': reason,
      'restock': restock,
    }, store: store);
    if (restock) await _move(actor, store, productId, qty, cost, id, 'return');
    await _ledger(
      actor,
      store,
      id,
      'return',
      method:
          refundMethod ??
          (sale.text('method') == 'mixed' ? 'cash' : sale.text('method')),
      cash: -(refund - credit),
      revenue: -refund,
      cogs: -cost,
      expense: restock ? 0 : cost,
    );
    await _put(
      actor,
      'sale',
      {
        ...sale.data,
        'lines': lines,
        'returned': sale.number('returned') + refund,
      },
      id: saleId,
      revision: sale.revision,
    );
  });

  Future<String> financeEntry({
    required String kind,
    required int value,
    required String description,
    String method = 'cash',
    String category = 'variable',
    String contact = '',
    String due = '',
    String group = '',
    String date = '',
  }) => _operation(Capability.finance, (actor, store) async {
    if (![
          'expense',
          'income',
          'owner_in',
          'owner_out',
          'loan',
          'xitique_in',
          'xitique_out',
        ].contains(kind) ||
        value <= 0) {
      throw const AppError('Movimento inválido.');
    }
    Money(value);
    _date(date);
    _date(due);
    FoundationService.requiredText(description, 'Descrição');
    if (kind == 'expense' && !expenseTypes.containsKey(category)) {
      throw const AppError('Tipo de despesa inválido.');
    }
    if (kind.startsWith('xitique')) await _recordById(group, 'xitique');
    final id = await _put(actor, 'finance_entry', {
      'kind': kind,
      'value': value,
      'description': description,
      'category': category,
      'contact': contact,
      'group': group,
      'date': date,
    }, store: store);
    final incoming = ['income', 'owner_in', 'xitique_in'].contains(kind);
    await _ledger(
      actor,
      store,
      id,
      kind,
      method: method,
      cash: incoming ? value : -value,
      revenue: kind == 'income' ? value : 0,
      expense: kind == 'expense' ? value : 0,
    );
    if (kind == 'loan') {
      await _debt(
        actor,
        store,
        id,
        contact,
        value,
        0,
        due: due,
        description: description,
      );
    }
    return id;
  });
  Future<void> payDebt(
    String id,
    int value, {
    String method = 'cash',
    String date = '',
  }) => _operation(Capability.finance, (actor, store) async {
    final debt = await _recordById(id, 'debt');
    final debtStore = debt.storeId;
    _date(date);
    if (debtStore == null ||
        value <= 0 ||
        value > debt.number('total') - debt.number('paid')) {
      throw const AppError('Pagamento ou estabelecimento inválido.');
    }
    final payment = await _put(actor, 'debt_payment', {
      'debt': id,
      'value': value,
      'method': method,
      'date': date.isEmpty ? _now.toIso8601String().substring(0, 10) : date,
      'user': actor.name,
    }, store: debtStore);
    await _put(
      actor,
      'debt',
      {...debt.data, 'paid': debt.number('paid') + value},
      id: id,
      revision: debt.revision,
    );
    await _ledger(
      actor,
      debtStore,
      payment,
      'debt_payment',
      method: method,
      cash: debt.text('direction') == 'receive' ? value : -value,
    );
  });
  Future<String> saveReusable(
    String kind,
    Json data, {
    String? id,
    int? revision,
  }) => _operation(
    ['resource', 'task', 'equipment'].contains(kind)
        ? Capability.poultry
        : Capability.finance,
    (actor, store) async {
      if (![
        'resource',
        'task',
        'equipment',
        'xitique',
        'recurring',
      ].contains(kind)) {
        throw const AppError('Registo inválido.');
      }
      FoundationService.requiredText(label(data, 'name'), 'Nome');
      if (kind == 'task' || kind == 'recurring') _date(label(data, 'due'));
      if (kind == 'recurring') {
        Money(amount(data, 'value'));
        if (amount(data, 'value') <= 0 ||
            label(data, 'due').isEmpty ||
            amount(data, 'everyDays') < 1) {
          throw const AppError(
            'Defina valor, primeira data e periodicidade em dias.',
          );
        }
      }
      if (kind == 'task' &&
          (amount(data, 'everyDays') < 0 || amount(data, 'everyDays') > 3650)) {
        throw const AppError('Periodicidade inválida.');
      }
      if (kind == 'equipment' && amount(data, 'count') < 0) {
        throw const AppError('Quantidade inválida.');
      }
      if (kind == 'resource') {
        if (label(data, 'photo').length > 4000000) {
          throw const AppError('Fotografia demasiado grande.');
        }
        Money(amount(data, 'price'));
        if (!['feed', 'treatment'].contains(label(data, 'type'))) {
          throw const AppError('Tipo de recurso inválido.');
        }
        final unit = label(data, 'unit').isEmpty ? 'kg' : label(data, 'unit');
        await _unit(unit);
        if (id != null) {
          final old = await _recordById(id, 'resource');
          final previousUnit = (await _resourceUnit(old)).id;
          if (previousUnit != unit &&
              (await _rows(
                "SELECT id FROM business_records WHERE kind='resource_stock' AND json_extract(data,'\$.resource')=? LIMIT 1",
                [id],
              )).isNotEmpty) {
            throw const AppError(
              'Este recurso já tem movimentos. Mantenha a unidade de registo.',
            );
          }
        }
        if (label(data, 'supplier').isNotEmpty) {
          await _recordById(label(data, 'supplier'), 'contact');
        }
      }
      if (kind == 'resource' && label(data, 'product').isNotEmpty) {
        await _product(label(data, 'product'));
      }
      return _put(
        actor,
        kind,
        data,
        id: id,
        revision: revision,
        store: ['task', 'recurring'].contains(kind) ? store : null,
      );
    },
  );
  Future<void> completeTask(String id) => _operation(Capability.poultry, (
    actor,
    store,
  ) async {
    final task = await _recordById(id, 'task');
    if (task.storeId != store) {
      throw const AppError('Estabelecimento inválido.');
    }
    final days = task.number('everyDays');
    final due = DateTime.tryParse(task.text('due')) ?? _now;
    await _put(
      actor,
      'task',
      {
        ...task.data,
        'done': days <= 0,
        'lastDone': _now.toIso8601String(),
        'due': days > 0
            ? due.add(Duration(days: days)).toIso8601String().substring(0, 10)
            : task.text('due'),
      },
      id: id,
      revision: task.revision,
    );
  });
  Future<void> payRecurring(String id, {String method = 'cash'}) => _operation(
    Capability.finance,
    (actor, store) async {
      final r = await _recordById(id, 'recurring');
      if (r.storeId != store) throw const AppError('Estabelecimento inválido.');
      final due = DateTime.parse(r.text('due'));
      final event = await _put(actor, 'finance_entry', {
        'kind': 'expense',
        'value': r.number('value'),
        'description': r.text('name'),
        'category': 'fixed',
        'recurring': id,
        'due': r.text('due'),
      }, store: store);
      await _ledger(
        actor,
        store,
        event,
        'expense',
        method: method,
        cash: -r.number('value'),
        expense: r.number('value'),
      );
      await _put(
        actor,
        'recurring',
        {
          ...r.data,
          'due': due
              .add(Duration(days: r.number('everyDays')))
              .toIso8601String()
              .substring(0, 10),
        },
        id: id,
        revision: r.revision,
      );
    },
  );
  Future<String> openCash(int opening) => _operation(Capability.finance, (
    actor,
    store,
  ) async {
    Money(opening);
    final existing = await _rows(
      "SELECT id FROM business_records WHERE kind='cash_session' AND store_id=? AND json_extract(data,'\$.closed')=0",
      [store],
    );
    if (existing.isNotEmpty) throw const AppError('Já existe um caixa aberto.');
    return _put(actor, 'cash_session', {
      'opening': opening,
      'closed': false,
    }, store: store);
  });
  Future<void> closeCash(String id, int counted, String reason) =>
      _operation(Capability.finance, (actor, store) async {
        Money(counted);
        final session = await _recordById(id, 'cash_session');
        if (session.storeId != store || session.data['closed'] == true) {
          throw const AppError('Caixa já fechado ou de outro estabelecimento.');
        }
        final values = await _rows(
          "SELECT COALESCE(SUM(cash_minor),0) AS total FROM business_ledger WHERE session_id=? AND method='cash'",
          [id],
        );
        final expected =
            session.number('opening') + amount(values.single, 'total');
        if (expected != counted) {
          FoundationService.requiredText(reason, 'Motivo da diferença');
        }
        await _put(
          actor,
          'cash_session',
          {
            ...session.data,
            'closed': true,
            'counted': counted,
            'expected': expected,
            'difference': counted - expected,
            'reason': reason,
            'closedAt': _now.toIso8601String(),
          },
          id: id,
          revision: session.revision,
        );
      });

  Future<String> createFlock({
    required String name,
    required int birds,
    required int cost,
    String supplier = '',
    String breed = '',
    String start = '',
    String photo = '',
    String notes = '',
    int? paid,
    String method = 'cash',
    String due = '',
  }) => _operation(Capability.poultry, (actor, store) async {
    FoundationService.requiredText(name, 'Lote');
    Money(cost);
    final payment = paid ?? cost;
    if (payment < 0 || payment > cost) {
      throw const AppError('Pagamento inválido.');
    }
    _date(start);
    if (birds <= 0 || birds > 1000000 || photo.length > 4000000) {
      throw const AppError('Quantidade de aves/fotografia inválida.');
    }
    if (supplier.isNotEmpty) await _recordById(supplier, 'contact');
    final id = await _put(actor, 'flock', {
      'name': name,
      'initial': birds,
      'alive': birds,
      'dead': 0,
      'sold': 0,
      'cost': cost,
      'initialCost': cost,
      'paid': payment,
      'value': cost,
      'revenue': 0,
      'closed': false,
      'supplier': supplier,
      'breed': breed,
      'start': start.isEmpty ? _now.toIso8601String().substring(0, 10) : start,
      'photo': photo,
      'notes': notes,
      'added': 0,
      'out': 0,
      'checked': false,
    }, store: store);
    await _ledger(actor, store, id, 'chicks', cash: -payment, method: method);
    await _debt(
      actor,
      store,
      id,
      supplier,
      cost,
      payment,
      direction: 'pay',
      due: due,
      description: 'Compra de pintos · $name',
    );
    return id;
  });
  Future<void> flockEvent(
    String flockId, {
    required String kind,
    int? expectedRevision,
    int count = 0,
    int value = 0,
    int qty = 0,
    String resource = '',
    String note = '',
    String date = '',
    int paid = 0,
    String contact = '',
    String due = '',
    String method = 'cash',
  }) => _operation(Capability.poultry, (actor, store) async {
    final flock = await _recordById(flockId, 'flock');
    if (flock.storeId != store || flock.data['deleted'] == true) {
      throw const AppError('Lote fechado ou de outro estabelecimento.');
    }
    if (expectedRevision != null && expectedRevision != flock.revision) {
      throw const AppError('O lote mudou. Actualize antes de registar.');
    }
    if (kind == 'close' && flock.isClosedFlock) {
      requireAdministrator(actor);
      if (flock.data['closed'] != true) {
        await _put(
          actor,
          'flock',
          {
            ...flock.data,
            'closed': true,
            'closedAt': _now.toIso8601String(),
            'closureReason': 'exhausted',
          },
          id: flock.id,
          revision: flock.revision,
        );
      }
      return;
    }
    if (flock.isClosedFlock) {
      throw const AppError(
        'Este lote terminou. Corrija o registo errado antes de lançar outro acontecimento.',
      );
    }
    void checkBalance(Json data) {
      final counts = [
        for (final key in ['initial', 'added', 'alive', 'sold', 'dead', 'out'])
          amount(data, key),
      ];
      if (counts.any((n) => n < 0) ||
          counts[0] + counts[1] !=
              counts[2] + counts[3] + counts[4] + counts[5]) {
        throw const AppError(
          'As quantidades do lote não coincidem. Corrija o histórico antes de continuar.',
        );
      }
    }

    checkBalance(flock.data);
    _date(date);
    Money(value);
    Money(paid);
    if (![
      'in',
      'death',
      'feed',
      'treatment',
      'cost',
      'sale',
      'other_out',
      'count',
      'weight',
      'close',
    ].contains(kind)) {
      throw const AppError('Evento inválido.');
    }
    final data = {...flock.data};
    if (kind == 'in') {
      if (count <= 0 || count > 1000000) {
        throw const AppError('Indique uma quantidade válida.');
      }
      FoundationService.requiredText(note, 'Motivo da entrada');
      data['added'] = flock.number('added') + count;
      data['alive'] = flock.number('alive') + count;
      data['cost'] = flock.number('cost') + value;
      data['value'] = flock.number('value') + value;
      data['checked'] = false;
    }
    if (kind == 'other_out') {
      FoundationService.requiredText(note, 'Motivo da saída');
      data['out'] = flock.number('out') + count;
    }
    var consumedCost = 0;
    if (['feed', 'treatment'].contains(kind)) {
      if (flock.number('alive') <= 0) {
        throw const AppError('Não há aves neste lote.');
      }
      final item = await _recordById(resource, 'resource');
      if (item.text('type') != kind) {
        throw const AppError(
          'Escolha uma ração ou medicamento do tipo correspondente.',
        );
      }
      consumedCost = await _consumeResource(actor, store, item, qty);
      data['cost'] = flock.number('cost') + consumedCost;
      data['value'] = flock.number('value') + consumedCost;
    }
    if (['death', 'sale', 'other_out'].contains(kind)) {
      if (count <= 0 || count > flock.number('alive')) {
        throw const AppError('Número de aves superior ao existente.');
      }
      data['alive'] = flock.number('alive') - count;
      if (kind == 'death') data['dead'] = flock.number('dead') + count;
      if (kind == 'sale' || kind == 'other_out' || data['alive'] == 0) {
        consumedCost = proportional(
          flock.number('value'),
          kind == 'death' ? flock.number('alive') : count,
          flock.number('alive'),
        );
        data['value'] = flock.number('value') - consumedCost;
      }
      data['checked'] = false;
    }
    if (kind == 'sale') {
      if (flock.data['checked'] != true) {
        throw const AppError('Faça a contagem física do lote antes de vender.');
      }
      if (paid > value) throw const AppError('Pagamento superior à venda.');
      data['sold'] = flock.number('sold') + count;
      data['revenue'] = flock.number('revenue') + value;
    }
    if (kind == 'count') {
      if (count != flock.number('alive')) {
        throw AppError(
          'Contagem diferente: esperado ${flock.number('alive')}. Registe mortes/saídas em falta antes de confirmar.',
        );
      }
      data['checked'] = true;
    }
    if (kind == 'cost') {
      if (flock.number('alive') <= 0) {
        throw const AppError('Não há aves para receber este custo.');
      }
      data['cost'] = flock.number('cost') + value;
      data['value'] = flock.number('value') + value;
    }
    if (kind == 'close') {
      requireAdministrator(actor);
      if (flock.number('alive') != 0) {
        throw const AppError(
          'Registe o destino de todas as aves antes de fechar.',
        );
      }
      data['closed'] = true;
      data['closedAt'] = _now.toIso8601String();
    }
    if (kind == 'weight' && qty <= 0) {
      throw const AppError('Indique o peso da amostra.');
    }
    checkBalance(data);
    if (amount(data, 'alive') == 0) {
      data['closed'] = true;
      data['checked'] = false;
      data['closedAt'] = _now.toIso8601String();
      data['closureReason'] = 'exhausted';
    }
    final id = await _put(actor, 'flock_event', {
      'flock': flockId,
      'kind': kind,
      'count': count,
      'value': value,
      'cost': consumedCost,
      'quantity': qty,
      'resource': resource,
      'note': note,
      'date': date.isEmpty ? _now.toIso8601String().substring(0, 10) : date,
      'paid': paid,
      'contact': contact,
      'user': actor.name,
    }, store: store);
    if (kind == 'in') {
      await _ledger(actor, store, id, 'flock_in', cash: -value, method: method);
    }
    if (kind == 'cost') {
      await _ledger(
        actor,
        store,
        id,
        'flock_cost',
        cash: -value,
        method: method,
      );
    }
    if (kind == 'death' || kind == 'other_out') {
      await _ledger(actor, store, id, kind, expense: consumedCost);
    }
    if (kind == 'sale') {
      await _ledger(
        actor,
        store,
        id,
        'flock_sale',
        method: method,
        cash: paid,
        revenue: value,
        cogs: consumedCost,
      );
      await _debt(
        actor,
        store,
        id,
        contact,
        value,
        paid,
        due: due,
        description: 'Frangos · ${flock.text('name')}',
      );
    }
    data['lastEvent'] = id;
    await _put(actor, 'flock', data, id: flockId, revision: flock.revision);
  });

  Future<Json> report({
    DateTime? from,
    DateTime? to,
    bool allStores = false,
    String module = '',
  }) => _serial(() async {
    await _require(Capability.reports);
    final start = from ?? DateTime(2000),
        end = to ?? _now.add(const Duration(days: 1));
    final args = <Object>[
      start.toUtc().millisecondsSinceEpoch,
      end.toUtc().millisecondsSinceEpoch,
    ];
    var shopOnly = module == 'shop' || module == 'poultry'
        ? " AND kind NOT IN ('chicks','flock_cost','flock_sale','death','other_out','flock_in','resource_purchase') AND record_id NOT IN (SELECT payment.id FROM business_records payment JOIN business_records debt ON debt.id=json_extract(payment.data,'\$.debt') JOIN business_records source ON source.id=json_extract(debt.data,'\$.source') WHERE payment.kind='debt_payment' AND (source.kind IN ('flock','flock_event','resource_purchase') OR json_extract(debt.data,'\$.origin')='poultry'))"
        : '';
    if (module == 'poultry') shopOnly = ' AND NOT (${shopOnly.substring(5)})';
    final scope = allStores ? '' : ' AND store_id=?';
    if (!allStores) args.add(await _store());
    final totals = (await _rows(
      'SELECT COALESCE(SUM(cash_minor),0) AS cash,COALESCE(SUM(revenue_minor),0) AS revenue,COALESCE(SUM(cogs_minor),0) AS cogs,COALESCE(SUM(expense_minor),0) AS expense FROM business_ledger WHERE created_at>=? AND created_at<?$scope$shopOnly',
      args,
    )).single;
    final ledger = await _rows(
      'SELECT * FROM business_ledger WHERE created_at>=? AND created_at<?$scope$shopOnly ORDER BY created_at DESC',
      args,
    );
    final debts = await _rows(
      "SELECT * FROM business_records WHERE kind='debt'${allStores ? '' : ' AND store_id=?'}",
      allStores ? [] : [await _store()],
    );
    var receive = 0, pay = 0;
    for (final row in debts) {
      final d = BusinessRecord.from(row);
      if (module == 'shop' || module == 'poultry') {
        final sources = await _rows(
          'SELECT kind FROM business_records WHERE id=?',
          [d.text('source')],
        );
        final poultry =
            d.text('origin') == 'poultry' ||
            [
              'flock',
              'flock_event',
              'resource_purchase',
            ].contains(sources.firstOrNull?['kind']);
        if (module == 'shop' ? poultry : !poultry) continue;
      }
      final outstanding = d.number('total') - d.number('paid');
      if (d.text('direction') == 'receive') {
        receive += outstanding;
      } else {
        pay += outstanding;
      }
    }
    final stocks = await _rows(
      module == 'poultry'
          ? "SELECT COALESCE(SUM(json_extract(data,'\$.value')),0) AS total FROM business_records WHERE kind IN ('resource_stock','flock')${allStores ? '' : ' AND store_id=?'}"
          : 'SELECT COALESCE(SUM(value_minor),0) AS total FROM stock_balances${allStores ? '' : ' WHERE store_id=?'}',
      allStores ? [] : [await _store()],
    );
    final byMonth = await _rows(
      "SELECT strftime('%Y-%m',created_at/1000,'unixepoch') AS month,SUM(revenue_minor) AS revenue,SUM(cogs_minor) AS cogs,SUM(expense_minor) AS expense FROM business_ledger WHERE created_at>=? AND created_at<?$scope$shopOnly GROUP BY month ORDER BY month",
      args,
    );
    final byUser = await _rows(
      'SELECT a.name, SUM(l.revenue_minor) AS revenue FROM business_ledger l JOIN accounts a ON a.id=l.user_id WHERE l.created_at>=? AND l.created_at<?${allStores ? '' : ' AND l.store_id=?'}$shopOnly GROUP BY a.id ORDER BY revenue DESC',
      args,
    );
    final popular = <String, Json>{};
    final activity = await _rows(
      "SELECT * FROM business_records WHERE kind IN ('sale','return') AND created_at>=? AND created_at<?$scope ORDER BY created_at",
      args,
    );
    for (final row in module == 'poultry' ? <Json>[] : activity) {
      final event = BusinessRecord.from(row);
      if (event.data['deleted'] == true) continue;
      if (event.kind == 'sale') {
        for (final raw in event.data['lines'] as List) {
          final line = Map<String, dynamic>.from(raw as Map);
          final id = label(line, 'product');
          final item = popular.putIfAbsent(
            id,
            () => {
              'name': label(line, 'name'),
              'unit': label(line, 'unit'),
              'quantity': 0,
              'revenue': 0,
            },
          );
          item['quantity'] =
              amount(item, 'quantity') + amount(line, 'quantity');
          item['revenue'] = amount(item, 'revenue') + amount(line, 'total');
        }
      } else {
        final id = event.text('product'), product = await _product(id);
        final item = popular.putIfAbsent(
          id,
          () => {
            'name': product.name,
            'unit': product.unit,
            'quantity': 0,
            'revenue': 0,
          },
        );
        item['quantity'] = amount(item, 'quantity') - event.number('quantity');
        item['revenue'] = amount(item, 'revenue') - event.number('refund');
      }
    }
    final top = popular.values.toList()
      ..sort((a, b) => amount(b, 'revenue').compareTo(amount(a, 'revenue')));
    return {
      ...totals,
      'users': byUser,
      'products': top,
      'profit':
          amount(totals, 'revenue') -
          amount(totals, 'cogs') -
          amount(totals, 'expense'),
      'receive': receive,
      'pay': pay,
      'stockValue': amount(stocks.single, 'total'),
      'ledger': ledger,
      'months': byMonth,
    };
  });
}
