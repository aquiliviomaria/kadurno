part of '../foundation/foundation_service.dart';

extension RecordManagement on FoundationService {
  Future<void> deleteProduct(String id, int revision, String reason) =>
      _serial(() async {
        await _db.transaction(() async {
          final actor = await _require(Capability.products);
          requireAdministrator(actor);
          FoundationService.requiredText(reason, 'Motivo');
          final old = await _product(id);
          if (old.revision != revision) {
            throw const AppError('O produto mudou. Actualize a lista.');
          }
          await (_db.update(_db.products)..where((p) => p.id.equals(id))).write(
            ProductsCompanion(
              active: const Value(false),
              revision: Value(old.revision + 1),
              updatedAt: Value(_now),
            ),
          );
          await _record(actor.businessId, actor.id, 'product.deleted', id, {
            'reason': reason,
            'before': old.toJson(),
            'after': {'active': false},
          });
        });
        await refresh();
      });

  Future<List<BusinessRecord>> managedRecords({bool deleted = false}) =>
      _serial(() async {
        await _require(null);
        final rows = await _rows(
          'SELECT * FROM business_records WHERE business_id=? ORDER BY created_at DESC',
          [business!.id],
        );
        return rows.map(BusinessRecord.from).where((r) {
          final permission = _readPermission(r.kind);
          return (r.storeId == null || r.storeId == selectedEstablishmentId) &&
              (permission == null || can(permission)) &&
              (r.data['deleted'] == true) == deleted &&
              ![
                'product_meta',
                'settings',
                'resource_stock',
                'unit',
              ].contains(r.kind);
        }).toList();
      });

  Future<void> updateRecordDetails(
    String id,
    int revision,
    String name,
    String notes,
  ) => _operation(null, (actor, store) async {
    final r = await _recordById(id);
    await _require(_readPermission(r.kind));
    if (r.data['deleted'] == true) {
      throw const AppError('O registo foi apagado.');
    }
    if (r.revision != revision) {
      throw const AppError('O registo mudou. Actualize antes de editar.');
    }
    final field = r.data.containsKey('name')
        ? 'name'
        : r.data.containsKey('description')
        ? 'description'
        : null;
    await _put(
      actor,
      r.kind,
      {
        ...r.data,
        ?field: FoundationService.requiredText(name, 'Nome / descrição'),
        r.data.containsKey('note') ? 'note' : 'notes': notes.trim(),
      },
      id: r.id,
      revision: r.revision,
      store: r.storeId,
    );
  });

  /// Logical deletion plus compensating entries keeps the financial history
  /// immutable. Dependent transactions must be reversed first.
  Future<void> deleteRecord(String id, int revision, String reason) =>
      _operation(null, (actor, store) async {
        requireAdministrator(actor);
        FoundationService.requiredText(reason, 'Motivo');
        final r = await _recordById(id);
        if (r.revision != revision || r.data['deleted'] == true) {
          throw const AppError('Actualize a lista antes de apagar.');
        }
        if (r.storeId != null && r.storeId != store) {
          throw const AppError('Seleccione a loja deste registo.');
        }
        if ([
          'return',
          'cash_session',
          'stock_intake',
          'product_meta',
          'settings',
          'resource_stock',
          'unit',
        ].contains(r.kind)) {
          throw const AppError(
            'Este registo consolida movimentos. Corrija os movimentos de origem; o histórico fica conservado.',
          );
        }
        if (r.kind == 'debt') {
          throw const AppError('Anule o registo de origem da dívida.');
        }
        final debts = (await _rows(
          "SELECT * FROM business_records WHERE kind='debt' AND json_extract(data,'\$.source')=?",
          [id],
        )).map(BusinessRecord.from).toList();
        for (final d in debts) {
          final paid = await _rows(
            "SELECT id FROM business_records WHERE kind='debt_payment' AND json_extract(data,'\$.debt')=? AND COALESCE(json_extract(data,'\$.deleted'),0)=0",
            [d.id],
          );
          if (paid.isNotEmpty) {
            throw const AppError('Anule primeiro os pagamentos desta dívida.');
          }
        }
        if (r.kind == 'resource') {
          final stocks = await _rows(
            "SELECT id FROM business_records WHERE kind='resource_stock' AND json_extract(data,'\$.resource')=? AND json_extract(data,'\$.quantity')>0 LIMIT 1",
            [id],
          );
          if (stocks.isNotEmpty) {
            throw const AppError(
              'Este recurso ainda tem stock. Corrija as entradas ou os consumos antes de apagar.',
            );
          }
        }
        if (r.kind == 'contact') {
          final owing = await _rows(
            "SELECT id FROM business_records WHERE kind='debt' AND json_extract(data,'\$.contact')=? AND json_extract(data,'\$.total')>json_extract(data,'\$.paid') LIMIT 1",
            [id],
          );
          if (owing.isNotEmpty) {
            throw const AppError(
              'Este contacto tem dívida pendente. Liquide ou anule a origem antes de apagar.',
            );
          }
        }
        if (r.kind == 'sale' && r.number('returned') > 0) {
          throw const AppError(
            'Esta venda já tem devoluções. Use o fluxo de devolução para o restante.',
          );
        }
        if (r.kind == 'flock') {
          final events = await _rows(
            "SELECT id FROM business_records WHERE kind='flock_event' AND json_extract(data,'\$.flock')=? AND COALESCE(json_extract(data,'\$.deleted'),0)=0",
            [id],
          );
          if (events.isNotEmpty) {
            throw const AppError(
              'Anule os registos do lote, do mais recente para o mais antigo, antes de o apagar.',
            );
          }
        }
        if (r.kind == 'flock_event') {
          final flock = await _recordById(r.text('flock'), 'flock');
          final latest = await _rows(
            "SELECT id FROM business_records WHERE kind='flock_event' AND json_extract(data,'\$.flock')=? AND COALESCE(json_extract(data,'\$.deleted'),0)=0 ORDER BY rowid DESC LIMIT 1",
            [flock.id],
          );
          if (latest.single['id'] != r.id) {
            throw const AppError(
              'Anule primeiro o registo mais recente deste lote.',
            );
          }
          final logs = await _rows(
            "SELECT details FROM audit_logs WHERE entity_id=? AND action='flock.updated' ORDER BY rowid DESC",
            [flock.id],
          );
          Json? previous;
          for (final log in logs) {
            final d = jsonDecode(log['details'] as String) as Map;
            final after = d['after'];
            if (after is Map &&
                after['lastEvent'] == id &&
                d['before'] is Map &&
                (d['before'] as Map)['lastEvent'] != id) {
              previous = Map<String, dynamic>.from(d['before'] as Map);
              break;
            }
          }
          if (previous == null) {
            throw const AppError(
              'Este registo antigo não tem dados de reversão. Registe uma correcção no lote.',
            );
          }
          await _put(
            actor,
            'flock',
            {
              ...previous,
              for (final key in ['photo', 'name', 'breed', 'notes'])
                key: flock.data[key],
            },
            id: flock.id,
            revision: flock.revision,
            store: store,
          );
          if (['feed', 'treatment'].contains(r.text('kind'))) {
            final stock = await _resourceStock(r.text('resource'), store);
            if (stock == null) {
              throw const AppError('Stock do recurso não encontrado.');
            }
            await _put(
              actor,
              'resource_stock',
              {
                ...stock.data,
                'quantity': stock.number('quantity') + r.number('quantity'),
                'value': stock.number('value') + r.number('cost'),
              },
              id: stock.id,
              revision: stock.revision,
              store: store,
            );
          }
        }
        if (r.kind == 'resource_purchase') {
          final used = await _rows(
            "SELECT id FROM business_records WHERE kind='flock_event' AND json_extract(data,'\$.resource')=? AND rowid>(SELECT rowid FROM business_records WHERE id=?) AND COALESCE(json_extract(data,'\$.deleted'),0)=0 LIMIT 1",
            [r.text('resource'), id],
          );
          if (used.isNotEmpty) {
            throw const AppError(
              'Anule primeiro os consumos deste recurso posteriores à compra.',
            );
          }
          final stock = await _resourceStock(r.text('resource'), store);
          if (stock == null ||
              stock.number('quantity') < r.number('quantity') ||
              stock.number('value') < r.number('total')) {
            throw const AppError(
              'O stock já foi usado. Anule primeiro os consumos.',
            );
          }
          await _put(
            actor,
            'resource_stock',
            {
              ...stock.data,
              'quantity': stock.number('quantity') - r.number('quantity'),
              'value': stock.number('value') - r.number('total'),
            },
            id: stock.id,
            revision: stock.revision,
            store: store,
          );
        }
        if (r.kind == 'debt_payment') {
          final debt = await _recordById(r.text('debt'), 'debt');
          if (debt.number('paid') < r.number('value')) {
            throw const AppError('A dívida mudou. Actualize a lista.');
          }
          await _put(
            actor,
            'debt',
            {...debt.data, 'paid': debt.number('paid') - r.number('value')},
            id: debt.id,
            revision: debt.revision,
            store: debt.storeId,
          );
        }
        final movements = await _rows(
          'SELECT * FROM stock_movements WHERE record_id=?',
          [id],
        );
        for (final m in movements) {
          if (amount(m, 'quantity') > 0) {
            final dependent = await _rows(
              "SELECT m.id FROM stock_movements m JOIN business_records r ON r.id=m.record_id WHERE m.product_id=? AND m.store_id=? AND m.rowid > (SELECT rowid FROM stock_movements WHERE id=?) AND COALESCE(json_extract(r.data,'\$.deleted'),0)=0 LIMIT 1",
              [m['product_id'] as String, store, m['id'] as String],
            );
            if (dependent.isNotEmpty) {
              throw const AppError(
                'Existem movimentos de stock posteriores. Anule-os primeiro.',
              );
            }
          }
          await _move(
            actor,
            store,
            m['product_id'] as String,
            -amount(m, 'quantity'),
            -amount(m, 'value_minor'),
            id,
            'reversal',
            allowExpired: true,
          );
        }
        final ledger = await _rows(
          'SELECT * FROM business_ledger WHERE record_id=?',
          [id],
        );
        for (final l in ledger) {
          await _ledger(
            actor,
            store,
            id,
            l['kind'] as String,
            method: l['method'] as String,
            cash: -amount(l, 'cash_minor'),
            revenue: -amount(l, 'revenue_minor'),
            cogs: -amount(l, 'cogs_minor'),
            expense: -amount(l, 'expense_minor'),
          );
        }
        for (final d in debts) {
          await _put(
            actor,
            'debt',
            {
              ...d.data,
              'total': 0,
              'paid': 0,
              'deleted': true,
              'deleteReason': reason,
            },
            id: d.id,
            revision: d.revision,
            store: d.storeId,
          );
        }
        await _put(
          actor,
          r.kind,
          {
            ...r.data,
            'deleted': true,
            'deletedAt': _now.toIso8601String(),
            'deleteReason': reason,
            if (r.kind == 'flock') ...{
              'alive': 0,
              'value': 0,
              'cost': 0,
              'revenue': 0,
              'closed': true,
            },
          },
          id: r.id,
          revision: r.revision,
          store: r.storeId,
        );
        await _record(actor.businessId, actor.id, '${r.kind}.deleted', id, {
          'reason': reason,
          'before': {...r.data}..remove('photo'),
          'compensated': ledger.length,
        });
      });
}
