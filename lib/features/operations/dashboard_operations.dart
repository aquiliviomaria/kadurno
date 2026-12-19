part of '../foundation/foundation_service.dart';

extension DashboardOperations on FoundationService {
  Future<Json> shopSummary(DateTime from, DateTime to) => _serial(() async {
    await _require(Capability.reports);
    final store = await _store();
    final entries = await _rows(
      '''SELECT l.*, r.kind AS document_kind, r.data AS document_data
      FROM business_ledger l JOIN business_records r ON r.id=l.record_id
      WHERE l.store_id=? AND l.created_at>=? AND l.created_at<?''',
      [
        store,
        from.toUtc().millisecondsSinceEpoch,
        to.toUtc().millisecondsSinceEpoch,
      ],
    );
    final documents = (await _rows(
      'SELECT * FROM business_records WHERE business_id=?',
      [business!.id],
    )).map(BusinessRecord.from).toList();
    final byId = {for (final r in documents) r.id: r};
    var revenue = 0,
        cogs = 0,
        expenses = 0,
        received = 0,
        withdrawals = 0,
        cash = 0;
    final saleIds = <String>{};
    final days = <String, int>{};
    for (final e in entries) {
      final kind = label(e, 'kind');
      final record = byId[label(e, 'record_id')];
      final debt = byId[record?.text('debt')];
      final source = byId[debt?.text('source')];
      final isSale = kind == 'sale' || kind == 'return';
      if (isSale) {
        revenue += amount(e, 'revenue_minor');
        cogs += amount(e, 'cogs_minor');
        received += amount(e, 'cash_minor');
        if (kind == 'sale' && record?.data['deleted'] != true) {
          saleIds.add(label(e, 'record_id'));
        }
        final day = DateTime.fromMillisecondsSinceEpoch(amount(e, 'created_at'))
            .toIso8601String()
            .substring(0, 10);
        days[day] = (days[day] ?? 0) + amount(e, 'revenue_minor');
      }
      if (kind == 'debt_payment' && source?.kind == 'sale') {
        received += amount(e, 'cash_minor');
      }
      if (['expense', 'return', 'loss', 'count'].contains(kind)) {
        expenses += amount(e, 'expense_minor');
      }
      if (kind == 'owner_out') withdrawals -= amount(e, 'cash_minor');
      if (![
            'chicks',
            'flock_cost',
            'flock_sale',
            'death',
            'other_out',
            'flock_in',
            'resource_purchase',
          ].contains(kind) &&
          !(kind == 'debt_payment' &&
              ([
                    'flock',
                    'flock_event',
                    'resource_purchase',
                  ].contains(source?.kind) ||
                  debt?.text('origin') == 'poultry'))) {
        cash += amount(e, 'cash_minor');
      }
    }
    var debts = 0;
    for (final d in documents.where(
      (r) =>
          r.kind == 'debt' &&
          r.storeId == store &&
          r.text('direction') == 'receive',
    )) {
      if (byId[d.text('source')]?.kind == 'sale' ||
          d.text('origin') == 'shop') {
        debts += d.number('total') - d.number('paid');
      }
    }
    final stocks = await _rows(
      '''SELECT p.id,p.name,p.cost_minor,s.quantity,s.value_minor,
      (SELECT MIN(expires) FROM stock_batches b WHERE b.store_id=? AND b.product_id=p.id AND b.remaining>0) AS expires
      FROM products p LEFT JOIN stock_balances s ON s.product_id=p.id AND s.store_id=?
      WHERE p.business_id=? AND p.active=1''',
      [store, store, business!.id],
    );
    final min = {
      for (final r in documents.where((r) => r.kind == 'product_meta'))
        r.text('product'): r.number('minimum'),
    };
    final low = <String>[], empty = <String>[], expiry = <String>[];
    for (final p in stocks) {
      if (amount(p, 'quantity') == 0) {
        empty.add(label(p, 'name'));
      } else if (amount(p, 'quantity') <= (min[label(p, 'id')] ?? 0)) {
        low.add(label(p, 'name'));
      }
      final date = DateTime.tryParse(label(p, 'expires'));
      if (date != null && date.isBefore(_now.add(const Duration(days: 8)))) {
        expiry.add('${p['name']} · ${p['expires']}');
      }
    }
    final session = documents
        .where(
          (r) =>
              r.kind == 'cash_session' &&
              r.storeId == store &&
              r.data['closed'] == false,
        )
        .firstOrNull;
    int? register;
    if (session != null) {
      final sum = (await _rows(
        "SELECT COALESCE(SUM(cash_minor),0) AS n FROM business_ledger WHERE session_id=? AND method='cash'",
        [session.id],
      )).single;
      register = session.number('opening') + amount(sum, 'n');
    }
    final incomplete = documents
        .where((r) => saleIds.contains(r.id))
        .any(
          (r) => (r.data['lines'] as List).any(
            (l) => amount(l as Json, 'cost') == 0,
          ),
        );
    return {
      'revenue': revenue,
      'sales': saleIds.length,
      'received': received,
      'cogs': cogs,
      'expense': expenses,
      'profit': revenue - cogs - expenses,
      'withdrawals': withdrawals,
      'cash': cash,
      'register': register,
      'receive': debts,
      'low': low,
      'empty': empty,
      'expiry': expiry,
      'incomplete': incomplete,
      'days': days,
    };
  });
}
