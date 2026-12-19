import 'dart:convert';

import '../../core/errors/app_error.dart';
import '../../core/database/operations_schema.dart';
import 'snapshot_validation.dart';

typedef SyncJson = Map<String, dynamic>;

Object? canonical(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((k) => k.toString()).toList()..sort();
    return {for (final k in keys) k: canonical(value[k])};
  }
  if (value is List) return value.map(canonical).toList();
  return value;
}

bool syncEqual(Object? a, Object? b) =>
    jsonEncode(canonical(a)) == jsonEncode(canonical(b));
String syncRowKey(String table, Map row) => switch (table) {
  'account_permissions' => '${row['account_id']}/${row['permission']}',
  'stock_balances' => '${row['store_id']}/${row['product_id']}',
  _ => row['id'] as String,
};

class SyncConflict extends AppError {
  const SyncConflict(super.message);
}

/// Three-way merge using the host's stored common ancestor. Never trusts a
/// baseline supplied by a peer, never silently overwrites a conflicting edit.
SyncJson mergeSnapshots(
  SyncJson base,
  SyncJson host,
  SyncJson peer, {
  String? actorId,
}) {
  final b = Map<String, dynamic>.from(base['tables'] as Map);
  final h = Map<String, dynamic>.from(host['tables'] as Map);
  final p = Map<String, dynamic>.from(peer['tables'] as Map);
  if ((h['businesses'] as List).single['id'] !=
          (p['businesses'] as List).single['id'] ||
      (b['businesses'] as List).single['id'] !=
          (h['businesses'] as List).single['id']) {
    throw const AppError('Os dispositivos pertencem a negócios diferentes.');
  }
  final actor = actorId == null
      ? null
      : (h['accounts'] as List)
            .cast<Map>()
            .where((a) => a['id'] == actorId && a['active'] == 1)
            .firstOrNull;
  if (actorId != null && actor == null) {
    throw const AppError('O utilizador foi desactivado.');
  }
  final admin = actor == null || actor['role'] == 'ADMIN';
  final grants = (h['account_permissions'] as List)
      .cast<Map>()
      .where((g) => g['account_id'] == actorId)
      .map((g) => g['permission'])
      .toSet();
  bool permitted(String capability) =>
      admin || capability == 'sales' || grants.contains(capability);
  void authorize(String table, SyncJson? before, SyncJson? after) {
    const immutable = {
      'audit_logs',
      'product_price_changes',
      'stock_movements',
      'business_ledger',
    };
    if (immutable.contains(table) && before != null) {
      throw const AppError(
        'Não é permitido alterar o histórico de outro dispositivo.',
      );
    }
    if (after == null) {
      throw const AppError(
        'Use a opção Apagar do Kadurno para conservar o histórico.',
      );
    }
    if (admin) return;
    if ([
      'businesses',
      'establishments',
      'accounts',
      'account_permissions',
    ].contains(table)) {
      throw const AppError(
        'Só o administrador pode sincronizar alterações de configuração e utilizadores.',
      );
    }
    if (table == 'products' ||
        table == 'product_categories' ||
        table == 'product_price_changes') {
      if (!permitted('products') ||
          table == 'products' &&
              ((before == null && after['active'] != 1) ||
                  (before != null && before['active'] != after['active']))) {
        throw const AppError('Sem permissão para alterar produtos.');
      }
    }
    if (table == 'product_categories' &&
        (after['name_key'] as String).startsWith('deleted:')) {
      throw const AppError('Só o administrador pode apagar categorias.');
    }
    if (table == 'business_ledger') {
      final cap = switch (after['kind']) {
        'sale' => 'sales',
        'purchase' => 'inventory',
        'initial' => 'products',
        'chicks' ||
        'flock_cost' ||
        'flock_sale' ||
        'death' ||
        'other_out' ||
        'flock_in' ||
        'resource_purchase' => 'poultry',
        'return' || 'reversal' => 'admin',
        _ => 'finance',
      };
      if (!permitted(cap)) {
        throw const AppError('Sem permissão para este movimento financeiro.');
      }
    }
    if (table == 'business_records') {
      final d = Map<String, dynamic>.from(
        jsonDecode(after['data'] as String) as Map,
      );
      if (d['deleted'] == true) {
        throw const AppError('Só o administrador pode apagar registos.');
      }
      final kind = after['kind'];
      if (kind == 'flock_event' && d['kind'] == 'close') {
        throw const AppError('Só o administrador pode fechar lotes.');
      }
      if (kind == 'flock' &&
          before != null &&
          (jsonDecode(before['data'] as String) as Map)['closed'] !=
              d['closed']) {
        final eventRow = (p['business_records'] as List)
            .cast<Map>()
            .where(
              (row) =>
                  row['id'] == d['lastEvent'] && row['kind'] == 'flock_event',
            )
            .firstOrNull;
        final event = eventRow == null
            ? null
            : jsonDecode(eventRow['data'] as String) as Map;
        final exhausted =
            permitted('poultry') &&
            d['closed'] == true &&
            d['alive'] == 0 &&
            d['closureReason'] == 'exhausted' &&
            event != null &&
            event['deleted'] != true &&
            event['flock'] == after['id'] &&
            ['sale', 'death', 'other_out'].contains(event['kind']);
        if (!exhausted) {
          throw const AppError(
            'Só o administrador pode alterar a activação do lote.',
          );
        }
      }
      if (kind == 'debt' && before != null && !permitted('finance')) {
        throw const AppError('Sem permissão para alterar dívidas existentes.');
      }
      final cap = switch (kind) {
        'sale' || 'contact' || 'pricing_calculation' => 'sales',
        'purchase' || 'adjustment' || 'stock_intake' => 'inventory',
        'product_meta' || 'unit' => 'products',
        'flock' ||
        'flock_event' ||
        'flock_photo' ||
        'resource' ||
        'resource_stock' ||
        'resource_purchase' ||
        'task' ||
        'equipment' => 'poultry',
        'settings' => 'settings',
        'return' => 'admin',
        'debt' => 'sales',
        _ => 'finance',
      };
      if (!permitted(cap)) {
        throw AppError('Sem permissão para sincronizar ${after['kind']}.');
      }
    }
    if ([
          'stock_balances',
          'stock_batches',
          'stock_movements',
        ].contains(table) &&
        !permitted('sales') &&
        !permitted('inventory')) {
      throw const AppError('Sem permissão de stock.');
    }
    if (after.containsKey('user_id') &&
        after['user_id'] != actorId &&
        table != 'audit_logs') {
      throw const AppError(
        'O autor do registo não corresponde ao utilizador emparelhado.',
      );
    }
    if (table == 'audit_logs' && after['user_id'] != actorId) {
      throw const AppError(
        'O autor da auditoria não corresponde ao utilizador emparelhado.',
      );
    }
  }

  final result = <String, dynamic>{};
  for (final table in backupTables) {
    Map<String, SyncJson> index(dynamic rows) => {
      for (final row in rows as List)
        syncRowKey(table, row as Map): Map<String, dynamic>.from(row),
    };
    final bi = index(b[table]), hi = index(h[table]), pi = index(p[table]);
    final merged = {...hi};
    for (final key in {...bi.keys, ...pi.keys}) {
      final old = bi[key], remote = pi[key], local = hi[key];
      if (syncEqual(old, remote)) continue;
      authorize(table, old, remote);
      if (syncEqual(local, remote)) continue;
      if (syncEqual(local, old)) {
        merged[key] = remote!;
        continue;
      }
      // A user can resolve a descriptive conflict by making both copies agree.
      // Revisions and timestamps may still differ after that correction.
      if (table == 'business_records' && local != null && remote != null) {
        final localContent = {...local}
          ..remove('revision')
          ..remove('updated_at')
          ..remove('user_id');
        final remoteContent = {...remote}
          ..remove('revision')
          ..remove('updated_at')
          ..remove('user_id');
        localContent['data'] = jsonDecode(local['data'] as String);
        remoteContent['data'] = jsonDecode(remote['data'] as String);
        if (syncEqual(localContent, remoteContent)) {
          merged[key] = {
            ...local,
            'user_id':
                (local['updated_at'] as int) > (remote['updated_at'] as int)
                ? local['user_id']
                : remote['user_id'],
            'revision': (local['revision'] as int) > (remote['revision'] as int)
                ? local['revision']
                : remote['revision'],
            'updated_at':
                (local['updated_at'] as int) > (remote['updated_at'] as int)
                ? local['updated_at']
                : remote['updated_at'],
          };
          continue;
        }
      }
      // Concurrent sales combine stock deltas only when neither stock nor
      // batch goes negative. Financial ledgers and sales remain append-only.
      final deltaFields = switch (table) {
        'stock_balances' => ['quantity', 'value_minor'],
        'stock_batches' => ['remaining'],
        _ => <String>[],
      };
      if (old != null &&
          local != null &&
          remote != null &&
          deltaFields.isNotEmpty) {
        final out = {...local};
        var compatible = true;
        for (final field in {...old.keys, ...local.keys, ...remote.keys}) {
          if (deltaFields.contains(field)) {
            final value =
                (local[field] as int) +
                (remote[field] as int) -
                (old[field] as int);
            if (value < 0 || value > 9000000000000) compatible = false;
            out[field] = value;
          } else if (!syncEqual(local[field], remote[field])) {
            compatible = false;
          }
        }
        if (compatible) {
          merged[key] = out;
          continue;
        }
      }
      // Payments on the same debt may add up; never exceed the outstanding sum.
      if (table == 'business_records' &&
          old != null &&
          local != null &&
          remote != null &&
          old['kind'] == 'debt') {
        final od = Map<String, dynamic>.from(
          jsonDecode(old['data'] as String) as Map,
        );
        final ld = Map<String, dynamic>.from(
          jsonDecode(local['data'] as String) as Map,
        );
        final rd = Map<String, dynamic>.from(
          jsonDecode(remote['data'] as String) as Map,
        );
        final paid =
            (ld['paid'] as int) + (rd['paid'] as int) - (od['paid'] as int);
        final lo = {...ld}..remove('paid'), ro = {...rd}..remove('paid');
        if (syncEqual(lo, ro) &&
            paid >= 0 &&
            paid <= (ld['total'] as int) &&
            ld['deleted'] != true) {
          merged[key] = {
            ...local,
            'data': jsonEncode({...ld, 'paid': paid}),
            'revision':
                (local['revision'] as int) +
                (remote['revision'] as int) -
                (old['revision'] as int),
            'updated_at':
                (local['updated_at'] as int) > (remote['updated_at'] as int)
                ? local['updated_at']
                : remote['updated_at'],
          };
          continue;
        }
      }
      String name = key;
      if (table == 'business_records' && remote != null) {
        final data = jsonDecode(remote['data'] as String) as Map;
        name = (data['name'] ?? data['description'] ?? remote['kind'])
            .toString();
      }
      if (table.startsWith('stock_')) {
        final productId = remote?['product_id'] ?? local?['product_id'];
        final product = (h['products'] as List)
            .cast<Map>()
            .where((p) => p['id'] == productId)
            .firstOrNull;
        name = 'stock de ${product?['name'] ?? 'produto'}';
      }
      throw SyncConflict(
        'Alterações incompatíveis em $name. Ambos os dispositivos conservaram os dados. Corrija esse registo num dos dispositivos e volte a sincronizar.',
      );
    }
    result[table] = merged.values.toList();
  }
  validateSnapshotDocuments(result);
  return {
    ...host,
    'createdAt': DateTime.now().toUtc().toIso8601String(),
    'tables': result,
  };
}
