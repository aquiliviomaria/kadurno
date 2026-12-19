part of '../foundation/foundation_service.dart';

extension SyncOperations on FoundationService {
  Future<Json?> _syncRead(String key) async {
    final rows = await _rows('SELECT data FROM local_sync_state WHERE key=?', [
      key,
    ]);
    return rows.isEmpty
        ? null
        : Map<String, dynamic>.from(
            jsonDecode(rows.single['data'] as String) as Map,
          );
  }

  Future<void> _syncWrite(String key, Json data) => _exec(
    'INSERT INTO local_sync_state(key,data) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET data=excluded.data',
    [key, jsonEncode(data)],
  );
  Future<Json> _syncSnapshot() async {
    final tables = <String, dynamic>{};
    for (final table in backupTables) {
      tables[table] = await _rows('SELECT * FROM $table');
    }
    return {
      'format': 'kadurno-snapshot',
      'schema': 3,
      'createdAt': _now.toIso8601String(),
      'business': business!.name,
      'tables': tables,
    };
  }

  Future<String?> lastSyncTime() =>
      _serial(() async => (await _syncRead('status'))?['at'] as String?);

  Future<Json> prepareSync(
    String hostDevice,
    String account,
    String businessId,
  ) => _serial(() async {
    if (configured) {
      await _require(null);
      if (business!.id != businessId) {
        throw const AppError(
          'Este QR pertence a outro negócio. Os dados actuais foram conservados.',
        );
      }
      if (currentUser!.id != account) {
        throw const AppError(
          'Entre no perfil indicado pelo administrador antes de sincronizar.',
        );
      }
    }
    final key = 'pending:$hostDevice';
    final pending = await _syncRead(key);
    if (pending != null) return pending;
    final request = <String, dynamic>{
      'request': _uuid.v4(),
      'device': deviceId,
      'account': account,
      'snapshot': configured ? await _syncSnapshot() : null,
    };
    await _syncWrite(key, request);
    return request;
  });

  /// Called only by the administrator's local authenticated QR session.
  Future<Json> acceptSync(Json request, String account) => _serial(() async {
    await _requireAdmin();
    final peer = FoundationService.requiredText(
      request['device'] as String,
      'Dispositivo',
    );
    if (peer == deviceId || request['account'] != account) {
      throw const AppError('Dispositivo ou perfil inválido.');
    }
    final user =
        await (_db.select(_db.accounts)
              ..where((a) => a.id.equals(account) & a.active.equals(true)))
            .getSingleOrNull();
    if (user == null) throw const AppError('O utilizador já não está activo.');
    final saved = await _syncRead('peer:$peer');
    if (saved != null && saved['account'] != account) {
      throw const AppError(
        'Este dispositivo já foi emparelhado com outro utilizador.',
      );
    }
    if (saved?['request'] == request['request']) {
      return Map<String, dynamic>.from(saved!['response'] as Map);
    }
    final current = await _syncSnapshot();
    final incoming = request['snapshot'];
    if (incoming != null && saved == null) {
      throw const AppError(
        'Não existe uma comparação inicial deste dispositivo. Emparelhe primeiro um Kadurno sem negócio configurado; depois poderá trabalhar offline e trazer as alterações.',
      );
    }
    final merged = incoming == null
        ? current
        : mergeSnapshots(
            Map<String, dynamic>.from(saved!['baseline'] as Map),
            current,
            Map<String, dynamic>.from(incoming as Map),
            actorId: account,
          );
    final response = <String, dynamic>{
      'request': request['request'],
      'account': account,
      'snapshot': merged,
      'host': deviceId,
    };
    await _db.transaction(() async {
      if (incoming != null) {
        await _restoreSnapshot(
          merged,
          synchronization: true,
          syncActor: currentUser!.id,
        );
      }
      await _syncWrite('peer:$peer', {
        'account': account,
        'baseline': merged,
        'request': request['request'],
        'response': response,
      });
      await _syncWrite('status', {'at': _now.toIso8601String()});
    });
    return response;
  });

  Future<void> finishSync(Json request, Json response, String hostDevice) =>
      _serial(() async {
        if (response['request'] != request['request'] ||
            response['host'] != hostDevice ||
            response['account'] != request['account']) {
          throw const AppError('Resposta de sincronização inválida.');
        }
        final snapshot = Map<String, dynamic>.from(response['snapshot'] as Map);
        Json merged = snapshot;
        if (configured) {
          await _require(null);
          if (currentUser!.id != request['account']) {
            throw const AppError(
              'A sessão mudou. Volte a entrar e a sincronizar.',
            );
          }
          // Preserve operations made locally while a response was travelling.
          merged = mergeSnapshots(
            Map<String, dynamic>.from(request['snapshot'] as Map),
            snapshot,
            await _syncSnapshot(),
          );
        }
        final previousProfile = _syncBoundUser;
        try {
          await _db.transaction(() async {
            _syncBoundUser ??= request['account'] as String;
            await _syncWrite('profile', {'user': _syncBoundUser});
            await _restoreSnapshot(
              merged,
              synchronization: true,
              syncActor: request['account'] as String,
            );
            await _exec('DELETE FROM local_sync_state WHERE key=?', [
              'pending:$hostDevice',
            ]);
            await _syncWrite('status', {'at': _now.toIso8601String()});
          });
        } catch (_) {
          _syncBoundUser = previousProfile;
          await refresh();
          rethrow;
        }
        await refresh();
      });

  Future<void> abandonPendingSync(String hostDevice) => _serial(() async {
    // Safe only after an explicit rejection response (the host did not commit).
    await _exec('DELETE FROM local_sync_state WHERE key=?', [
      'pending:$hostDevice',
    ]);
  });
}
