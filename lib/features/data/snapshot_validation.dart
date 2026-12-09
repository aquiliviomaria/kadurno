import 'dart:convert';

import '../../core/errors/app_error.dart';

/// Validate references stored inside JSON documents in addition to SQL foreign keys.
void validateSnapshotDocuments(Map<String, dynamic> tables) {
  final records = tables['business_records'] as List;
  final ids = {for (final r in records) (r as Map)['id']: r['kind']};
  final products = {
    for (final p in tables['products'] as List) (p as Map)['id'],
  };
  const kinds = {
    'contact',
    'product_meta',
    'settings',
    'purchase',
    'adjustment',
    'sale',
    'return',
    'debt',
    'debt_payment',
    'finance_entry',
    'recurring',
    'xitique',
    'cash_session',
    'flock',
    'flock_event',
    'resource',
    'task',
    'equipment',
  };
  void reference(dynamic id, String kind, {bool optional = false}) {
    if (optional && (id == null || id == '')) return;
    if (id is! String ||
        (kind == 'product' ? !products.contains(id) : ids[id] != kind)) {
      throw const AppError(
        'A cópia contém uma referência inválida num documento.',
      );
    }
  }

  int integer(Map d, String key) {
    final value = d[key];
    if (value is! int || value < 0 || value > 9000000000000) {
      throw const AppError('A cópia contém uma quantidade ou valor inválido.');
    }
    return value;
  }

  for (final product in tables['products'] as List) {
    integer(product as Map, 'cost_minor');
    integer(product, 'price_minor');
  }
  for (final raw in records) {
    final r = raw as Map, kind = r['kind'];
    if (!kinds.contains(kind)) {
      throw const AppError('Tipo de documento desconhecido na cópia.');
    }
    final decoded = jsonDecode(r['data'] as String);
    if (decoded is! Map) throw const AppError('Documento inválido na cópia.');
    final d = decoded;
    if (d['photo'] != null) {
      if (d['photo'] is! String) throw const AppError('Fotografia inválida.');
      if ((d['photo'] as String).isNotEmpty &&
          base64Decode(d['photo'] as String).length > 3 * 1024 * 1024) {
        throw const AppError('Fotografia demasiado grande.');
      }
    }
    if (kind == 'product_meta' ||
        kind == 'purchase' ||
        kind == 'adjustment' ||
        kind == 'return') {
      reference(d['product'], 'product');
    }
    if (kind == 'resource') reference(d['product'], 'product', optional: true);
    if (kind == 'return') reference(d['sale'], 'sale');
    if (kind == 'debt_payment') reference(d['debt'], 'debt');
    if (kind == 'flock_event') reference(d['flock'], 'flock');
    if (kind == 'debt') {
      reference(d['contact'], 'contact');
      if (integer(d, 'paid') > integer(d, 'total') ||
          !['receive', 'pay'].contains(d['direction'])) {
        throw const AppError('Saldo de dívida inválido.');
      }
      if (!ids.containsKey(d['source'])) {
        throw const AppError('Origem da dívida não encontrada.');
      }
    }
    if (kind == 'sale') {
      integer(d, 'total');
      integer(d, 'paid');
      if (d['lines'] is! List || (d['lines'] as List).isEmpty) {
        throw const AppError('Venda sem linhas.');
      }
      for (final line in d['lines'] as List) {
        if (line is! Map) throw const AppError('Linha de venda inválida.');
        reference(line['product'], 'product');
        if (integer(line, 'returned') > integer(line, 'quantity')) {
          throw const AppError('Quantidade devolvida inválida.');
        }
        integer(line, 'total');
        integer(line, 'cost');
      }
    }
    if (kind == 'flock') {
      final initial = integer(d, 'initial'),
          alive = integer(d, 'alive'),
          dead = integer(d, 'dead'),
          sold = integer(d, 'sold');
      if (alive + dead + sold > initial ||
          (d['closed'] == true && alive != 0)) {
        throw const AppError('Contagem de aves inválida.');
      }
      integer(d, 'value');
      integer(d, 'cost');
    }
    if (kind == 'recurring' &&
        (integer(d, 'everyDays') < 1 ||
            integer(d, 'value') < 1 ||
            DateTime.tryParse(d['due']?.toString() ?? '') == null)) {
      throw const AppError('Despesa recorrente inválida.');
    }
  }
  final batches = <String, int>{};
  for (final b in tables['stock_batches'] as List) {
    final key = '${b['store_id']}/${b['product_id']}';
    batches[key] = (batches[key] ?? 0) + integer(b as Map, 'remaining');
  }
  final balanceKeys = <String>{};
  for (final b in tables['stock_balances'] as List) {
    final key = '${b['store_id']}/${b['product_id']}';
    balanceKeys.add(key);
    if (integer(b as Map, 'quantity') != (batches[key] ?? 0)) {
      throw const AppError('O stock não coincide com os lotes.');
    }
  }
  if (batches.entries.any(
    (e) => e.value != 0 && !balanceKeys.contains(e.key),
  )) {
    throw const AppError('Existe um lote sem saldo de stock.');
  }
}
