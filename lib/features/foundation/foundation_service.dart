import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../core/database/database.dart';
import '../../core/database/operations_schema.dart';
import '../data/snapshot_validation.dart';
import '../data/sync_merge.dart';
import '../../core/errors/app_error.dart';
import '../../core/security/passwords.dart';
import '../../core/money/money.dart';
import '../../core/money/pricing.dart';
import '../contacts/phone.dart';

part '../contacts/contact_history.dart';
part '../operations/record_management.dart';
part '../products/product_operations.dart';
part '../products/unit_operations.dart';
part '../products/media_operations.dart';
part '../operations/debt_operations.dart';
part '../operations/poultry_operations.dart';
part '../products/pricing_operations.dart';
part '../operations/operations_service.dart';
part '../operations/stock_intake_operations.dart';
part '../products/barcode_operations.dart';
part '../operations/dashboard_operations.dart';
part '../data/data_operations.dart';
part '../data/sync_operations.dart';

enum Capability {
  establishments('Gerir estabelecimentos'),
  users('Gerir utilizadores'),
  audit('Consultar auditoria'),
  products('Gerir produtos'),
  inventory('Registar compras e quantidades'),
  sales('Registar vendas'),
  finance('Gerir caixa, despesas e dívidas'),
  poultry('Gerir criação de frangos'),
  reports('Consultar relatórios'),
  settings('Configurar negócio');

  const Capability(this.label);
  final String label;
}

class UserSummary {
  const UserSummary(
    this.id,
    this.name,
    this.username,
    this.role,
    this.active, {
    this.requiresPassword = true,
  });
  factory UserSummary.from(Account a) => UserSummary(
    a.id,
    a.name,
    a.username,
    a.role,
    a.active,
    requiresPassword: a.passwordHash.isNotEmpty,
  );
  final String id, name, username, role;
  final bool active;
  final bool requiresPassword;
}

class SetupInput {
  const SetupInput({
    required this.business,
    required this.establishment,
    required this.name,
    required this.username,
    this.password = '',
    this.location = '',
    this.currency = 'MZN',
    this.rounding = 'cent',
    this.commercial = true,
    this.poultry = false,
    this.finance = true,
  });
  final String business,
      establishment,
      location,
      name,
      username,
      password,
      currency,
      rounding;
  final bool commercial, poultry, finance;
}

class FoundationService extends ChangeNotifier {
  FoundationService(
    this._db, {
    required this.deviceId,
    Passwords? passwords,
    DateTime Function()? clock,
    Stopwatch? idleClock,
  }) : _passwords = passwords ?? Passwords(),
       _clock = clock ?? DateTime.now,
       _idle = idleClock ?? Stopwatch();
  final AppDatabase _db;
  final Passwords _passwords;
  final DateTime Function() _clock;
  final String deviceId;
  final _uuid = const Uuid();
  final Stopwatch _idle;
  int _sessionGeneration = 0;
  Future<void> _queue = Future.value();
  BusinessesData? business;
  UserSummary? currentUser;
  List<UserSummary> loginUsers = [];
  List<UserSummary> users = [];
  List<Establishment> establishments = [];
  List<MeasureUnit> units = [...standardUnits];
  List<AuditLog> audit = [];
  Set<Capability> permissions = {};
  String? selectedEstablishmentId;
  String? _syncBoundUser;
  int _externalActivities = 0;
  bool get externalActivityActive => _externalActivities > 0;
  Future<T> externalActivity<T>(Future<T> Function() action) async {
    _externalActivities++;
    try {
      return await action();
    } finally {
      _externalActivities--;
      touch();
    }
  }

  bool get configured => business != null;
  bool get signedIn => currentUser != null;
  bool get isAdmin => currentUser?.role == 'ADMIN';
  void requireAdministrator(Account actor) {
    if (actor.role != 'ADMIN') {
      throw const AppError(
        'Apenas o administrador pode apagar registos ou alterar a activação.',
      );
    }
  }

  bool can(Capability permission) =>
      signedIn && permissions.contains(permission);
  DateTime get _now => _clock().toUtc();

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<void> initialize() async {
    await _db.customStatement(
      'CREATE TABLE IF NOT EXISTS local_sync_state (key TEXT PRIMARY KEY, data TEXT NOT NULL)',
    );
    _syncBoundUser = (await _syncRead('profile'))?['user'] as String?;
    business = await _db.select(_db.businesses).getSingleOrNull();
    if (business != null) {
      // A new secure-storage identity after restore is a distinct local device.
      await _db
          .into(_db.devices)
          .insert(
            DevicesCompanion.insert(
              id: deviceId,
              businessId: business!.id,
              createdAt: _now,
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }
    await refresh();
  }

  void touch() {
    if (signedIn) {
      _idle
        ..reset()
        ..start();
    }
  }

  void checkIdle() {
    if (externalActivityActive) return;
    if (signedIn &&
        _idle.elapsed >= Duration(minutes: business?.autoLockMinutes ?? 5)) {
      lock();
    }
  }

  void lock() {
    _sessionGeneration++;
    currentUser = null;
    permissions = {};
    users = [];
    establishments = [];
    units = [...standardUnits];
    audit = [];
    selectedEstablishmentId = null;
    _idle.stop();
    notifyListeners();
  }

  Future<void> refresh() async {
    final generation = _sessionGeneration;
    final principal = currentUser?.id;
    business = await _db.select(_db.businesses).getSingleOrNull();
    loginUsers =
        (await (_db.select(_db.accounts)
                  ..where((a) => a.active.equals(true))
                  ..orderBy([(a) => OrderingTerm.asc(a.name)]))
                .get())
            .map(UserSummary.from)
            .where((u) => _syncBoundUser == null || u.id == _syncBoundUser)
            .toList();
    if (principal != null) {
      final account = await (_db.select(
        _db.accounts,
      )..where((a) => a.id.equals(principal))).getSingleOrNull();
      if (generation != _sessionGeneration) return;
      if (account == null || !account.active) {
        lock();
        return;
      }
      final grants = await (_db.select(
        _db.accountPermissions,
      )..where((p) => p.accountId.equals(account.id))).get();
      final allowed = account.role == 'ADMIN'
          ? Capability.values.toSet()
          : Capability.values
                .where(
                  (p) =>
                      p != Capability.users &&
                      (p == Capability.sales ||
                          grants.any((g) => g.permission == p.name)),
                )
                .toSet();
      final stores = await (_db.select(
        _db.establishments,
      )..orderBy([(e) => OrderingTerm.asc(e.name)])).get();
      final team = allowed.contains(Capability.users)
          ? (await _db.select(_db.accounts).get())
                .map(UserSummary.from)
                .toList()
          : <UserSummary>[];
      final events = allowed.contains(Capability.audit)
          ? await (_db.select(_db.auditLogs)
                  ..orderBy([(a) => OrderingTerm.desc(a.createdAt)])
                  ..limit(200))
                .get()
          : <AuditLog>[];
      final measures = await _loadUnits();
      if (generation != _sessionGeneration || currentUser?.id != principal) {
        return;
      }
      currentUser = UserSummary.from(account);
      permissions = allowed;
      units = measures;
      establishments = stores;
      users = team;
      audit = events;
      final active = stores.where((e) => e.active).toList();
      if (!active.any((e) => e.id == selectedEstablishmentId)) {
        selectedEstablishmentId = active.firstOrNull?.id;
      }
    }
    notifyListeners();
  }

  static String requiredText(String value, String label, {int max = 120}) {
    final clean = value.trim();
    if (clean.isEmpty || clean.length > max) {
      throw AppError('$label: introduza entre 1 e $max caracteres.');
    }
    return clean;
  }

  static String normalizeUsername(String value) {
    final clean = value.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9._-]{3,40}$').hasMatch(clean)) {
      throw const AppError(
        'Utilizador: use 3 a 40 letras sem acentos, números, ponto, hífen ou sublinhado.',
      );
    }
    return clean;
  }

  static void validateSettings(
    String currency,
    String rounding,
    bool commercial,
    bool poultry,
    bool finance,
    int minutes,
  ) {
    if (!['MZN', 'USD', 'ZAR', 'EUR'].contains(currency) ||
        !['cent', 'nearest', 'up', 'down', 'five', 'ten'].contains(rounding)) {
      throw const AppError('Moeda ou arredondamento inválido.');
    }
    if (!commercial && !poultry && !finance) {
      throw const AppError('Seleccione pelo menos um módulo.');
    }
    if (![1, 5, 10, 15].contains(minutes)) {
      throw const AppError('Tempo de bloqueio inválido.');
    }
  }

  Future<void> setup(SetupInput input) => _serial(() async {
    if (configured) throw const AppError('O negócio já está configurado.');
    final businessName = requiredText(input.business, 'Negócio');
    final store = requiredText(input.establishment, 'Estabelecimento');
    final name = requiredText(input.name, 'Nome');
    final username = normalizeUsername(input.username);
    if (input.location.length > 200) {
      throw const AppError('Localização demasiado longa.');
    }
    validateSettings(
      input.currency,
      input.rounding,
      input.commercial,
      input.poultry,
      input.finance,
      5,
    );
    final hash = input.password.isEmpty
        ? ''
        : await _passwords.hash(input.password);
    final businessId = _uuid.v4(), userId = _uuid.v4();
    await _db.transaction(() async {
      if (await _db.select(_db.businesses).getSingleOrNull() != null) {
        throw const AppError('O negócio já está configurado.');
      }
      await _db
          .into(_db.businesses)
          .insert(
            BusinessesCompanion.insert(
              id: businessId,
              name: businessName,
              currency: Value(input.currency),
              rounding: Value(input.rounding),
              commercial: Value(input.commercial),
              poultry: Value(input.poultry),
              finance: Value(input.finance),
              createdAt: _now,
            ),
          );
      await _db
          .into(_db.devices)
          .insert(
            DevicesCompanion.insert(
              id: deviceId,
              businessId: businessId,
              createdAt: _now,
            ),
          );
      await _db
          .into(_db.establishments)
          .insert(
            EstablishmentsCompanion.insert(
              id: _uuid.v4(),
              businessId: businessId,
              name: store,
              location: Value(input.location.trim()),
              createdAt: _now,
            ),
          );
      await _db
          .into(_db.accounts)
          .insert(
            AccountsCompanion.insert(
              id: userId,
              businessId: businessId,
              name: name,
              username: username,
              role: 'ADMIN',
              passwordHash: hash,
              createdAt: _now,
            ),
          );
      await _record(businessId, userId, 'business.created', businessId, {
        'name': businessName,
        'establishment': store,
      });
    });
    // Select the acting user after setup; no persistent session token.
    await refresh();
  });

  Future<void> login(String userId, String password) => _serial(() async {
    lock();
    if (_syncBoundUser != null && userId != _syncBoundUser) {
      throw const AppError(
        'Este dispositivo está associado a outro utilizador.',
      );
    }
    final generation = _sessionGeneration;
    String? error;
    Account? authenticated;
    await _db.transaction(() async {
      final account = await (_db.select(
        _db.accounts,
      )..where((a) => a.id.equals(userId))).getSingleOrNull();
      if (account == null || !account.active) {
        error = 'Utilizador ou senha inválidos.';
        return;
      }
      if (account.lockedUntil != null && _now.isBefore(account.lockedUntil!)) {
        error =
            'Aguarde até ${account.lockedUntil!.toLocal().toString().substring(11, 19)} para tentar novamente.';
        return;
      }
      final valid =
          account.passwordHash.isEmpty ||
          await _passwords.verify(password, account.passwordHash);
      if (!valid) {
        final attempts = account.failedAttempts + 1;
        await (_db.update(
          _db.accounts,
        )..where((a) => a.id.equals(userId))).write(
          AccountsCompanion(
            failedAttempts: Value(attempts),
            lockedUntil: Value(
              attempts >= 5 ? _now.add(const Duration(minutes: 1)) : null,
            ),
          ),
        );
        await _record(account.businessId, userId, 'auth.failed', userId, {
          'attempt': attempts,
        });
        error = attempts >= 5
            ? 'Demasiadas tentativas. Aguarde 1 minuto.'
            : 'Utilizador ou senha inválidos.';
      } else {
        await (_db.update(
          _db.accounts,
        )..where((a) => a.id.equals(userId))).write(
          const AccountsCompanion(
            failedAttempts: Value(0),
            lockedUntil: Value(null),
          ),
        );
        await _record(account.businessId, userId, 'auth.login', userId, {
          'method': account.passwordHash.isEmpty ? 'profile' : 'password',
        });
        authenticated = account;
      }
    });
    if (error != null) throw AppError(error!);
    if (generation != _sessionGeneration) return;
    currentUser = UserSummary.from(authenticated!);
    touch();
    await refresh();
  });

  Future<void> logout() => _serial(() async {
    final user = currentUser;
    lock();
    if (user != null) {
      await _db.transaction(
        () => _record(business!.id, user.id, 'auth.logout', user.id, {}),
      );
    }
  });

  Future<Account> _require(Capability? permission) async {
    checkIdle();
    final id = currentUser?.id;
    if (id == null) throw const AppError('Inicie sessão para continuar.');
    final account = await (_db.select(
      _db.accounts,
    )..where((a) => a.id.equals(id))).getSingle();
    if (!account.active) {
      lock();
      throw const AppError('Utilizador desactivado.');
    }
    if (permission != null &&
        permission != Capability.sales &&
        account.role != 'ADMIN') {
      final grant =
          await (_db.select(_db.accountPermissions)..where(
                (p) =>
                    p.accountId.equals(id) &
                    p.permission.equals(permission.name),
              ))
              .getSingleOrNull();
      if (grant == null) {
        throw const AppError('Não tem permissão para esta operação.');
      }
    }
    return account;
  }

  Future<void> saveEstablishment({
    String? id,
    required String name,
    String location = '',
    bool active = true,
    String reason = '',
  }) => _serial(() async {
    name = requiredText(name, 'Estabelecimento');
    if (location.length > 200) {
      throw const AppError('Localização demasiado longa.');
    }
    await _db.transaction(() async {
      final actor = await _require(Capability.establishments);
      if (id == null) requireAdministrator(actor);
      final old = id == null
          ? null
          : await (_db.select(
              _db.establishments,
            )..where((e) => e.id.equals(id))).getSingle();
      if ((old == null && !active) || (old != null && old.active != active)) {
        requireAdministrator(actor);
      }
      if (old != null && old.active && !active) {
        final count = await (_db.select(
          _db.establishments,
        )..where((e) => e.active.equals(true))).get();
        if (count.length <= 1) {
          throw const AppError(
            'Mantenha pelo menos um estabelecimento activo.',
          );
        }
      }
      final entityId = id ?? _uuid.v4();
      if (id == null) {
        await _db
            .into(_db.establishments)
            .insert(
              EstablishmentsCompanion.insert(
                id: entityId,
                businessId: actor.businessId,
                name: name,
                location: Value(location.trim()),
                active: Value(active),
                createdAt: _now,
              ),
            );
      } else {
        await (_db.update(
          _db.establishments,
        )..where((e) => e.id.equals(id))).write(
          EstablishmentsCompanion(
            name: Value(name),
            location: Value(location.trim()),
            active: Value(active),
          ),
        );
      }
      await _record(
        actor.businessId,
        actor.id,
        old == null ? 'establishment.created' : 'establishment.updated',
        entityId,
        {
          'reason': reason,
          'before': old == null
              ? null
              : {
                  'name': old.name,
                  'location': old.location,
                  'active': old.active,
                },
          'after': {
            'name': name,
            'location': location.trim(),
            'active': active,
          },
        },
      );
    });
    await refresh();
  });

  Future<Set<Capability>> permissionsFor(String id) async {
    await _require(Capability.users);
    final rows = await (_db.select(
      _db.accountPermissions,
    )..where((p) => p.accountId.equals(id))).get();
    return Capability.values
        .where((p) => rows.any((r) => r.permission == p.name))
        .toSet();
  }

  Future<void> saveUser({
    String? id,
    required String name,
    required String username,
    required String role,
    String? password,
    bool removePassword = false,
    bool active = true,
    String reason = '',
    Set<Capability> grants = const {},
  }) => _serial(() async {
    // Managing users is restricted to ADMIN, even if a malformed grant is inserted.
    final initialActor = await _require(Capability.users);
    if (initialActor.role != 'ADMIN') {
      throw const AppError('Apenas o administrador pode gerir utilizadores.');
    }
    name = requiredText(name, 'Nome');
    username = normalizeUsername(username);
    if (!['ADMIN', 'MANAGER', 'SELLER'].contains(role)) {
      throw const AppError('Perfil inválido.');
    }
    if (removePassword && password != null && password.isNotEmpty) {
      throw const AppError(
        'Escolha definir uma senha ou permitir acesso sem senha.',
      );
    }
    // Empty hash explicitly means a password-free profile. Existing hashes stay
    // untouched unless an administrator explicitly removes or replaces them.
    final String? hash = removePassword
        ? ''
        : password == null || password.isEmpty
        ? (id == null ? '' : null)
        : await _passwords.hash(password);
    await _db.transaction(() async {
      final actor = await _require(Capability.users);
      if (actor.role != 'ADMIN') {
        throw const AppError('Apenas o administrador pode gerir utilizadores.');
      }
      final old = id == null
          ? null
          : await (_db.select(
              _db.accounts,
            )..where((a) => a.id.equals(id))).getSingle();
      final duplicate = await (_db.select(
        _db.accounts,
      )..where((a) => a.username.equals(username))).getSingleOrNull();
      if (duplicate != null && duplicate.id != id) {
        throw const AppError('Esse nome de utilizador já existe.');
      }
      if (id == actor.id && (!active || role != 'ADMIN')) {
        throw const AppError(
          'Não pode desactivar ou retirar o seu próprio perfil de administrador.',
        );
      }
      final entityId = id ?? _uuid.v4();
      if (id == null) {
        await _db
            .into(_db.accounts)
            .insert(
              AccountsCompanion.insert(
                id: entityId,
                businessId: actor.businessId,
                name: name,
                username: username,
                role: role,
                passwordHash: hash!,
                active: Value(active),
                createdAt: _now,
              ),
            );
      } else {
        await (_db.update(_db.accounts)..where((a) => a.id.equals(id))).write(
          AccountsCompanion(
            name: Value(name),
            username: Value(username),
            role: Value(role),
            active: Value(active),
            passwordHash: hash == null ? const Value.absent() : Value(hash),
            failedAttempts: hash == null
                ? const Value.absent()
                : const Value(0),
            lockedUntil: hash == null
                ? const Value.absent()
                : const Value(null),
          ),
        );
      }
      await (_db.delete(
        _db.accountPermissions,
      )..where((p) => p.accountId.equals(entityId))).go();
      // Delegated user administration would permit privilege escalation.
      for (final grant in grants.where((g) => g != Capability.users)) {
        await _db
            .into(_db.accountPermissions)
            .insert(
              AccountPermissionsCompanion.insert(
                accountId: entityId,
                permission: grant.name,
              ),
            );
      }
      await _record(
        actor.businessId,
        actor.id,
        old == null ? 'user.created' : 'user.updated',
        entityId,
        {
          'reason': reason,
          'before': old == null
              ? null
              : {
                  'name': old.name,
                  'username': old.username,
                  'role': old.role,
                  'active': old.active,
                  'requiresPassword': old.passwordHash.isNotEmpty,
                },
          'after': {
            'name': name,
            'username': username,
            'role': role,
            'active': active,
            'requiresPassword': (hash ?? old?.passwordHash ?? '').isNotEmpty,
          },
          'permissions': grants
              .where((g) => g != Capability.users)
              .map((g) => g.name)
              .toList(),
          'passwordChanged': hash != null,
        },
      );
    });
    await refresh();
  });

  Future<void> saveSettings({
    required String name,
    required String currency,
    required String rounding,
    required bool commercial,
    required bool poultry,
    required bool finance,
    required int autoLockMinutes,
    int? defaultMargin,
  }) => _serial(() async {
    name = requiredText(name, 'Negócio');
    if (defaultMargin != null &&
        (defaultMargin < 0 || defaultMargin >= 10000)) {
      throw const AppError('Margem inválida.');
    }
    validateSettings(
      currency,
      rounding,
      commercial,
      poultry,
      finance,
      autoLockMinutes,
    );
    await _db.transaction(() async {
      final actor = await _require(Capability.settings);
      final old = await _db.select(_db.businesses).getSingle();
      if (commercial != old.commercial ||
          poultry != old.poultry ||
          finance != old.finance) {
        requireAdministrator(actor);
      }
      if (currency != old.currency &&
          (await (_db.select(_db.products)..limit(1)).getSingleOrNull() !=
                  null ||
              (await _rows('SELECT id FROM business_ledger LIMIT 1'))
                  .isNotEmpty)) {
        throw const AppError(
          'A moeda não pode ser alterada depois de registar produtos ou movimentos.',
        );
      }
      await (_db.update(
        _db.businesses,
      )..where((b) => b.id.equals(actor.businessId))).write(
        BusinessesCompanion(
          name: Value(name),
          currency: Value(currency),
          rounding: Value(rounding),
          commercial: Value(commercial),
          poultry: Value(poultry),
          finance: Value(finance),
          autoLockMinutes: Value(autoLockMinutes),
        ),
      );
      await _record(
        actor.businessId,
        actor.id,
        'business.updated',
        actor.businessId,
        {
          'before': old.toJson(),
          'after': {
            'name': name,
            'currency': currency,
            'rounding': rounding,
            'commercial': commercial,
            'poultry': poultry,
            'finance': finance,
            'autoLockMinutes': autoLockMinutes,
          },
        },
      );
      if (defaultMargin != null) {
        await _put(actor, 'settings', {
          'margin': defaultMargin,
        }, id: 'settings:${actor.businessId}');
      }
    });
    await refresh();
  });

  void selectEstablishment(String id) {
    checkIdle();
    if (!signedIn || !establishments.any((e) => e.id == id && e.active)) {
      throw const AppError('Estabelecimento indisponível.');
    }
    selectedEstablishmentId = id;
    touch();
    notifyListeners();
  }

  Future<void> _record(
    String businessId,
    String? userId,
    String action,
    String entityId,
    Map<String, Object?> details,
  ) => _db
      .into(_db.auditLogs)
      .insert(
        AuditLogsCompanion.insert(
          id: _uuid.v4(),
          businessId: businessId,
          userId: Value(userId),
          deviceId: deviceId,
          action: action,
          entityId: entityId,
          details: jsonEncode(details),
          createdAt: _now,
        ),
      )
      .then((_) {});
}
