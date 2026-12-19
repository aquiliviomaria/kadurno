part of '../foundation/foundation_service.dart';

extension DataOperations on FoundationService {
  Future<void> _requireAdmin() async {
    if ((await _require(null)).role != 'ADMIN') {
      throw const AppError(
        'Só o administrador pode copiar ou transferir o negócio.',
      );
    }
  }

  Future<Json> exportSnapshot() => _serial(() async {
    final generation = _sessionGeneration;
    await _requireAdmin();
    final snapshot = await _db.transaction(() async {
      final tables = <String, dynamic>{};
      for (final table in backupTables) {
        tables[table] = await _rows('SELECT * FROM $table');
      }
      return <String, dynamic>{
        'format': 'kadurno-snapshot',
        'schema': 3,
        'createdAt': _now.toIso8601String(),
        'business': business!.name,
        'tables': tables,
      };
    });
    if (generation != _sessionGeneration) {
      throw const AppError('A sessão terminou.');
    }
    return snapshot;
  });
  Future<void> restoreSnapshot(Json snapshot, {bool replace = false}) =>
      _serial(() => _restoreSnapshot(snapshot, replace: replace));

  Future<void> _restoreSnapshot(
    Json snapshot, {
    bool replace = false,
    bool synchronization = false,
    String? syncActor,
  }) async {
    final generation = _sessionGeneration;
    if (configured && !synchronization) {
      await _requireAdmin();
      if (!replace) {
        throw const AppError('Confirme a substituição do negócio actual.');
      }
    }
    if (snapshot['format'] != 'kadurno-snapshot' ||
        snapshot['schema'] != 3 ||
        snapshot['tables'] is! Map) {
      throw const AppError('Cópia incompatível com esta versão.');
    }
    final tables = Map<String, dynamic>.from(snapshot['tables'] as Map);
    if (tables.keys.toSet().difference(backupTables.toSet()).isNotEmpty ||
        backupTables.any((t) => tables[t] is! List)) {
      throw const AppError('Estrutura da cópia inválida.');
    }
    validateSnapshotDocuments(tables);
    final businesses = tables['businesses'] as List,
        accounts = tables['accounts'] as List;
    if (businesses.length != 1 ||
        !accounts.any((a) => a['role'] == 'ADMIN' && a['active'] == 1)) {
      throw const AppError(
        'A cópia precisa de um negócio e de um administrador activo.',
      );
    }
    await _db.transaction(() async {
      // Only local trigger definitions are reinstated; imported SQL is never run.
      final triggers = await _rows(
        "SELECT name,sql FROM sqlite_master WHERE type='trigger' AND sql IS NOT NULL",
      );
      for (final t in triggers) {
        await _exec(
          'DROP TRIGGER "${(t['name'] as String).replaceAll('"', '""')}"',
          [],
        );
      }
      for (final table in backupTables.reversed) {
        await _exec('DELETE FROM $table', []);
      }
      for (final table in backupTables) {
        final columnInfo = await _rows('PRAGMA table_info($table)');
        final columns = columnInfo.map((r) => r['name'] as String).toSet();
        final columnTypes = {
          for (final c in columnInfo)
            c['name'] as String: (c['type'] as String).toUpperCase(),
        };
        final records = tables[table] as List;
        if (records.length > 250000) {
          throw const AppError('A cópia contém demasiados registos.');
        }
        for (final item in records) {
          final row = Map<String, dynamic>.from(item as Map);
          if (row.isEmpty || row.keys.toSet().difference(columns).isNotEmpty) {
            throw const AppError('Colunas inválidas na cópia.');
          }
          if (row.values.any(
            (v) => v != null && v is! String && v is! int && v is! double,
          )) {
            throw const AppError('Tipo inválido na cópia.');
          }
          for (final entry in row.entries) {
            if (entry.value == null) continue;
            final type = columnTypes[entry.key]!;
            if ((type.contains('INT') || type.contains('BOOL')) &&
                    entry.value is! int ||
                type.contains('TEXT') && entry.value is! String) {
              throw const AppError('Tipo de coluna inválido na cópia.');
            }
          }
          await _exec(
            'INSERT INTO $table (${row.keys.map((k) => '"$k"').join(',')}) VALUES(${List.filled(row.length, '?').join(',')})',
            row.values.toList().cast<Object?>(),
          );
        }
      }
      if ((await _rows('PRAGMA foreign_key_check')).isNotEmpty) {
        throw const AppError('Existem referências inválidas na cópia.');
      }
      for (final t in triggers) {
        await _exec(t['sql'] as String, []);
      }
      final businessId = (businesses.single as Map)['id'] as String;
      await _db
          .into(_db.devices)
          .insertOnConflictUpdate(
            DevicesCompanion.insert(
              id: deviceId,
              businessId: businessId,
              createdAt: _now,
            ),
          );
      await _record(
        businessId,
        synchronization ? syncActor : null,
        synchronization ? 'sync.received' : 'backup.restored',
        businessId,
        {'sourceDate': snapshot['createdAt'], 'replaced': replace},
      );
      if (!synchronization) {
        await _exec('DELETE FROM local_sync_state', []);
      }
      if (generation != _sessionGeneration) {
        throw const AppError('A sessão terminou. A reposição foi cancelada.');
      }
    });
    if (!synchronization) {
      _syncBoundUser = null;
      lock();
      selectedEstablishmentId = null;
    }
    await refresh();
  }
}
