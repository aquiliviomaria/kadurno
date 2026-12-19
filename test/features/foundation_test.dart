import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/core/database/database.dart';
import 'package:kadurno/core/errors/app_error.dart';
import 'package:kadurno/features/foundation/foundation_service.dart';

import '../support.dart';

void main() {
  late AppDatabase db;
  late FoundationService service;
  var now = DateTime.utc(2026, 12, 6, 12);
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    service = FoundationService(
      db,
      deviceId: 'test-device',
      passwords: FastPasswords(),
      clock: () => now,
    );
    await service.initialize();
  });
  tearDown(() async {
    service.dispose();
    await db.close();
  });

  test(
    'setup persists business, administrator, store and audit atomically',
    () async {
      await service.setup(setup);
      expect(service.configured, isTrue);
      expect(service.signedIn, isFalse);
      final account = await db.select(db.accounts).getSingle();
      expect(account.role, 'ADMIN');
      expect(account.username, 'aquilivio');
      expect(account.passwordHash, isNot(setup.password));
      expect(await db.select(db.establishments).get(), hasLength(1));
      expect(await db.select(db.auditLogs).get(), hasLength(1));
      await expectLater(service.setup(setup), throwsA(isA<AppError>()));
      expect(await db.select(db.businesses).get(), hasLength(1));
      await signInAdmin(service);
      expect(service.permissions, Capability.values.toSet());
    },
  );

  test('failed audit insert rolls back entire onboarding', () async {
    await db.customStatement(
      "CREATE TRIGGER reject_audit BEFORE INSERT ON audit_logs BEGIN SELECT RAISE(ABORT, 'disk simulation'); END",
    );
    await expectLater(service.setup(setup), throwsA(anything));
    expect(await db.select(db.businesses).get(), isEmpty);
    expect(await db.select(db.accounts).get(), isEmpty);
    expect(await db.select(db.establishments).get(), isEmpty);
    expect(await db.select(db.devices).get(), isEmpty);
  });

  test('audit has foreign keys and cannot be changed or deleted', () async {
    await service.setup(setup);
    await expectLater(
      db.customStatement("UPDATE audit_logs SET action='edited'"),
      throwsA(anything),
    );
    await expectLater(
      db.customStatement('DELETE FROM audit_logs'),
      throwsA(anything),
    );
    await expectLater(
      db
          .into(db.establishments)
          .insert(
            EstablishmentsCompanion.insert(
              id: 'bad',
              businessId: 'missing',
              name: 'Bad',
              createdAt: now,
            ),
          ),
      throwsA(anything),
    );
    expect(await db.select(db.auditLogs).get(), hasLength(1));
  });

  test(
    'seller cannot mutate management data, explicit grants are enforced',
    () async {
      await service.setup(setup);
      await signInAdmin(service);
      await service.saveUser(
        name: 'Carlos',
        username: 'carlos',
        role: 'SELLER',
        password: 'vendedor123',
      );
      final seller = service.users.firstWhere((u) => u.username == 'carlos');
      await service.logout();
      await service.login(seller.id, 'vendedor123');
      expect(service.users, isEmpty);
      expect(service.audit, isEmpty);
      await expectLater(
        service.saveEstablishment(name: 'Negado'),
        throwsA(isA<AppError>()),
      );
      await expectLater(
        service.saveUser(
          name: 'Intruso',
          username: 'intruso',
          role: 'ADMIN',
          password: 'intruso123',
        ),
        throwsA(isA<AppError>()),
      );
      await service.logout();
      await signInAdmin(service);
      await service.saveUser(
        id: seller.id,
        name: 'Carlos',
        username: 'carlos',
        role: 'SELLER',
        grants: {Capability.establishments},
      );
      await service.logout();
      await service.login(seller.id, 'vendedor123');
      await expectLater(
        service.saveEstablishment(name: 'Banca'),
        throwsA(isA<AppError>()),
      );
      final store = service.establishments.single;
      await service.saveEstablishment(id: store.id, name: 'Banca');
      expect(service.establishments, hasLength(1));
      expect(service.establishments.single.name, 'Banca');
      expect(service.can(Capability.users), isFalse);
    },
  );

  test('self demotion, duplicate username and last store deactivation are rejected', () async {
    await service.setup(setup);
    await signInAdmin(service);
    final admin = service.currentUser!;
    await expectLater(
      service.saveUser(
        id: admin.id,
        name: admin.name,
        username: admin.username,
        role: 'SELLER',
      ),
      throwsA(isA<AppError>()),
    );
    await expectLater(
      service.saveUser(
        name: 'Outro',
        username: ' Aquilivio ',
        role: 'SELLER',
        password: 'segredo999',
      ),
      throwsA(isA<AppError>()),
    );
    final store = service.establishments.single;
    await expectLater(
      service.saveEstablishment(id: store.id, name: store.name, active: false),
      throwsA(isA<AppError>()),
    );
    expect((await db.select(db.accounts).getSingle()).role, 'ADMIN');
    expect((await db.select(db.establishments).getSingle()).active, isTrue);
  });

  test(
    'five concurrent failed attempts persist lockout and cannot race',
    () async {
      await service.setup(setup);
      final id = service.loginUsers.single.id;
      await Future.wait(
        List.generate(5, (_) async {
          await expectLater(
            service.login(id, 'incorrecta'),
            throwsA(isA<AppError>()),
          );
        }),
      );
      expect((await db.select(db.accounts).getSingle()).failedAttempts, 5);
      await expectLater(
        service.login(id, setup.password),
        throwsA(isA<AppError>()),
      );
      service.dispose();
      service = FoundationService(
        db,
        deviceId: 'test-device',
        passwords: FastPasswords(),
        clock: () => now,
      );
      await service.initialize();
      await expectLater(
        service.login(id, setup.password),
        throwsA(isA<AppError>()),
      );
      now = now.add(const Duration(minutes: 2));
      await service.login(id, setup.password);
      expect(service.signedIn, isTrue);
      expect((await db.select(db.accounts).getSingle()).failedAttempts, 0);
    },
  );

  test(
    'password reset preserves identity and inactive users cannot log in',
    () async {
      await service.setup(setup);
      await signInAdmin(service);
      await service.saveUser(
        name: 'Maria',
        username: 'maria',
        role: 'MANAGER',
        password: 'antes123',
      );
      final id = service.users.firstWhere((u) => u.username == 'maria').id;
      await service.saveUser(
        id: id,
        name: 'Maria',
        username: 'maria',
        role: 'MANAGER',
        password: 'depois123',
      );
      await service.logout();
      await expectLater(
        service.login(id, 'antes123'),
        throwsA(isA<AppError>()),
      );
      await service.login(id, 'depois123');
      await service.logout();
      await signInAdmin(service);
      await service.saveUser(
        id: id,
        name: 'Maria',
        username: 'maria',
        role: 'MANAGER',
        active: false,
      );
      expect(service.loginUsers.any((u) => u.id == id), isFalse);
      service.lock();
      await expectLater(
        service.login(id, 'depois123'),
        throwsA(isA<AppError>()),
      );
      final logs = await db.select(db.auditLogs).get();
      expect(
        logs.any(
          (l) =>
              l.details.contains('antes123') || l.details.contains('depois123'),
        ),
        isFalse,
      );
    },
  );

  test(
    'settings and selected store are validated; lock clears private snapshot',
    () async {
      await service.setup(setup);
      await signInAdmin(service);
      await service.saveSettings(
        name: 'Novo negócio',
        currency: 'MZN',
        rounding: 'five',
        commercial: true,
        poultry: true,
        finance: false,
        autoLockMinutes: 1,
      );
      expect(service.business!.rounding, 'five');
      await service.saveEstablishment(name: 'Banca');
      final second = service.establishments.firstWhere(
        (e) => e.name == 'Banca',
      );
      service.selectEstablishment(second.id);
      expect(service.selectedEstablishmentId, second.id);
      service.lock();
      expect(service.audit, isEmpty);
      expect(service.users, isEmpty);
      expect(service.establishments, isEmpty);
      expect(
        () => service.selectEstablishment(second.id),
        throwsA(isA<AppError>()),
      );
    },
  );

  test('database survives close/reopen and never restores an authenticated session', () async {
    final dir = await Directory.systemTemp.createTemp('kadurno-test-');
    final file = File('${dir.path}/db.sqlite');
    final disk = AppDatabase(NativeDatabase(file));
    final first = FoundationService(
      disk,
      deviceId: 'disk-device',
      passwords: FastPasswords(),
    );
    await first.initialize();
    await first.setup(setup);
    await signInAdmin(first);
    await first.saveEstablishment(name: 'Segunda loja');
    first.dispose();
    await disk.close();
    final reopened = AppDatabase(NativeDatabase(file));
    final second = FoundationService(
      reopened,
      deviceId: 'disk-device',
      passwords: FastPasswords(),
    );
    await second.initialize();
    expect(second.configured, isTrue);
    expect(second.signedIn, isFalse);
    await signInAdmin(second);
    expect(second.establishments, hasLength(2));
    expect(
      (await reopened.customSelect('PRAGMA user_version').getSingle())
          .read<int>('user_version'),
      3,
    );
    expect(
      await reopened.customSelect('PRAGMA foreign_key_check').get(),
      isEmpty,
    );
    second.dispose();
    await reopened.close();
    await dir.delete(recursive: true);
  });

  test('inactivity locks at the configured timeout', () async {
    service.dispose();
    final idle = TestStopwatch();
    service = FoundationService(
      db,
      deviceId: 'test-device',
      passwords: FastPasswords(),
      idleClock: idle,
    );
    await service.initialize();
    await service.setup(setup);
    await signInAdmin(service);
    idle.time = const Duration(minutes: 4);
    service.checkIdle();
    expect(service.signedIn, isTrue);
    idle.time = const Duration(minutes: 5);
    service.checkIdle();
    expect(service.signedIn, isFalse);
    expect(service.users, isEmpty);
    expect(service.audit, isEmpty);
  });

  test(
    'locking during password verification cancels session creation',
    () async {
      await service.setup(setup);
      final verifier = ControlledPasswords();
      service.dispose();
      service = FoundationService(
        db,
        deviceId: 'test-device',
        passwords: verifier,
      );
      await service.initialize();
      final login = service.login(service.loginUsers.single.id, setup.password);
      await verifier.started.future;
      service.lock();
      verifier.finish.complete(true);
      await login;
      expect(service.signedIn, isFalse);
      expect(service.audit, isEmpty);
    },
  );
}

class ControlledPasswords extends FastPasswords {
  final started = Completer<void>(), finish = Completer<bool>();
  @override
  Future<bool> verify(String password, String encoded) {
    started.complete();
    return finish.future;
  }
}

class TestStopwatch extends Stopwatch {
  Duration time = Duration.zero;
  @override
  Duration get elapsed => time;
  @override
  void reset() {
    time = Duration.zero;
  }
}
