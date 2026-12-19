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
    'unit',
    'pricing_calculation',
    'manual_debt',
    'contact',
    'product_meta',
    'settings',
    'purchase',
    'stock_intake',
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
    'resource_stock',
    'resource_purchase',
    'flock_photo',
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

  final barcodeOwners = <String, String>{};
  final productBusinesses = {
    for (final p in tables['products'] as List)
      (p as Map)['id']: p['business_id'],
  };
  void registerCode(dynamic code, String product) {
    if (code is! String ||
        code.trim() != code ||
        code.isEmpty ||
        code.length > 128) {
      throw const AppError('Código de barras inválido na cópia.');
    }
    final key = '${productBusinesses[product]}:$code';
    final owner = barcodeOwners[key];
    if (owner != null && owner != product) {
      throw const AppError('Código de barras duplicado na cópia.');
    }
    barcodeOwners[key] = product;
  }

  for (final product in tables['products'] as List) {
    if ((product as Map)['barcode'] != null && product['barcode'] != '') {
      registerCode(product['barcode'], product['id'] as String);
    }
    integer(product, 'cost_minor');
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
    if (kind == 'product_meta' && d['barcodes'] != null) {
      if (d['barcodes'] is! List || (d['barcodes'] as List).length > 5000) {
        throw const AppError('Códigos de barras inválidos na cópia.');
      }
      for (final code in d['barcodes'] as List) {
        registerCode(code, d['product'] as String);
      }
    }
    if (kind == 'stock_intake') {
      if (d['purchases'] is! List ||
          (d['purchases'] as List).isEmpty ||
          (d['purchases'] as List).length > 200 ||
          d['fingerprint'] is! String ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(d['fingerprint'] as String)) {
        throw const AppError('Registo em massa inválido na cópia.');
      }
      integer(d, 'total');
      for (final id in d['purchases'] as List) {
        reference(id, 'purchase');
      }
    }
    if (kind == 'unit') {
      if (integer(d, 'factor') == 0 ||
          d['category'] is! String ||
          d['symbol'] is! String ||
          d['name'] is! String ||
          d['fractional'] is! bool) {
        throw const AppError('Unidade inválida na cópia.');
      }
    }
    if (kind == 'unit') {
      const standardCategories = {
        'unit': 'count',
        'kg': 'mass',
        'g': 'mass',
        'l': 'volume',
        'ml': 'volume',
        'box': 'box',
        'bag': 'bag',
        'pack': 'pack',
        'dozen': 'count',
      };
      var base = d['base'];
      final visited = {r['id']};
      while (base != null && base != '') {
        if (!visited.add(base)) {
          throw const AppError('Conversão circular na cópia.');
        }
        if (standardCategories.containsKey(base)) {
          if (d['category'] != standardCategories[base]) {
            throw const AppError('Unidades incompatíveis na cópia.');
          }
          break;
        }
        reference(base, 'unit');
        final parent = jsonDecode(
          (records.firstWhere((raw) => raw['id'] == base) as Map)['data']
              as String,
        ) as Map;
        if (parent['category'] != d['category']) {
          throw const AppError('Unidades incompatíveis na cópia.');
        }
        base = parent['base'];
      }
    }
    if ((kind == 'product_meta' ||
            kind == 'resource' ||
            kind == 'resource_purchase') &&
        d['unit'] != null &&
        ![
          'unit',
          'kg',
          'g',
          'l',
          'ml',
          'box',
          'bag',
          'pack',
          'dozen',
        ].contains(d['unit'])) {
      reference(d['unit'], 'unit');
    }
    if (kind == 'pricing_calculation') {
      if (!['service', 'food'].contains(d['mode']) ||
          d['name'] is! String ||
          d['fields'] is! Map ||
          d['ingredients'] is! List ||
          ![
            'cent',
            'nearest',
            'up',
            'down',
            'five',
            'ten',
          ].contains(d['rounding']) ||
          d['productionUnit'] is! String) {
        throw const AppError('Cálculo de preço inválido na cópia.');
      }
      if (d['profitMode'] != null &&
          !['margin', 'amount'].contains(d['profitMode'])) {
        throw const AppError('Modo de lucro inválido na cópia.');
      }
      final fields = d['fields'] as Map;
      if (d['profitMode'] == 'amount' &&
          (fields['profit'] is! String ||
              !RegExp(r'^\d{1,11}([.,]\d{1,2})?$')
                  .hasMatch(fields['profit'] as String))) {
        throw const AppError('Lucro pretendido inválido na cópia.');
      }
      for (final key in [
        'hour',
        'materials',
        'transport',
        'other',
        'fixed',
        'packaging',
        'energy',
        'labor',
        'tax',
        'payment',
        'commission',
        'platform',
        'fees',
        'duration',
        'yield',
        'margin',
        'manual',
      ]) {
        final value = fields[key];
        if (value is! String ||
            (value.isNotEmpty &&
                !RegExp(r'^\d{1,11}([.,]\d{1,3})?$').hasMatch(value))) {
          throw const AppError('Campo de precificação inválido na cópia.');
        }
      }
      for (final rawIngredient in d['ingredients'] as List) {
        if (rawIngredient is! Map) {
          throw const AppError('Ingrediente inválido na cópia.');
        }
        final ingredient = rawIngredient;
        for (final key in ['qty', 'purchaseQty', 'purchaseCost', 'cost']) {
          integer(ingredient, key);
        }
        if (ingredient['name'] is! String ||
            ingredient['unit'] is! String ||
            ingredient['purchaseUnit'] is! String) {
          throw const AppError('Unidade de ingrediente inválida.');
        }
        if (ingredient['qty'] == 0 || ingredient['purchaseQty'] == 0) {
          throw const AppError('Quantidade do ingrediente inválida na cópia.');
        }
        for (final key in ['unit', 'purchaseUnit']) {
          if (![
            'unit',
            'kg',
            'g',
            'l',
            'ml',
            'box',
            'bag',
            'pack',
            'dozen',
          ].contains(ingredient[key])) {
            reference(ingredient[key], 'unit');
          }
        }
      }
    }
    if (kind == 'product_meta') {
      reference(d['supplier'], 'contact', optional: true);
    }
    if (kind == 'resource_stock' || kind == 'resource_purchase') {
      reference(d['resource'], 'resource');
      integer(d, 'quantity');
      integer(d, kind == 'resource_stock' ? 'value' : 'total');
    }
    if (kind == 'flock_photo') reference(d['flock'], 'flock');
    if (kind == 'resource') {
      reference(d['product'], 'product', optional: true);
      reference(d['supplier'], 'contact', optional: true);
      if (d['price'] != null) integer(d, 'price');
    }
    if (kind == 'manual_debt') {
      if (integer(d, 'paid') > integer(d, 'total') ||
          !['shop', 'poultry', 'other'].contains(d['origin'])) {
        throw const AppError('Dívida anterior inválida na cópia.');
      }
    }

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
      if (d['payments'] != null) {
        final payments = d['payments'];
        if (payments is! List || payments.isEmpty || payments.length > 4) {
          throw const AppError('Pagamentos inválidos na cópia.');
        }
        final methods = <String>{};
        var paid = 0, tendered = 0;
        for (final payment in payments) {
          if (payment is! Map ||
              !['cash', 'mpesa', 'emola', 'bank'].contains(payment['method']) ||
              !methods.add(payment['method'] as String)) {
            throw const AppError('Meio de pagamento inválido na cópia.');
          }
          final received = integer(payment, 'amount'),
              given = integer(payment, 'tendered');
          if (received > given ||
              (payment['method'] != 'cash' && received != given)) {
            throw const AppError('Troco inválido na cópia.');
          }
          paid += received;
          tendered += given;
        }
        if (paid != integer(d, 'paid') ||
            tendered != integer(d, 'tendered') ||
            paid > integer(d, 'total') ||
            tendered - paid != integer(d, 'change')) {
          throw const AppError('Os pagamentos não coincidem com a venda.');
        }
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
      if ((d['deleted'] != true &&
              alive +
                      dead +
                      sold +
                      (d['out'] == null ? 0 : integer(d, 'out')) !=
                  initial + (d['added'] == null ? 0 : integer(d, 'added'))) ||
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
