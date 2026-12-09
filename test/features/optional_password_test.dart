import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/core/database/database.dart';
import 'package:kadurno/core/errors/app_error.dart';
import 'package:kadurno/features/foundation/foundation_service.dart';

import '../support.dart';

void main() {
  late AppDatabase db;
  late FoundationService service;
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    service = FoundationService(
      db,
      deviceId: 'optional-password-test',
      passwords: FastPasswords(),
    );
    await service.initialize();
  });
  tearDown(() async {
    service.dispose();
    await db.close();
  });

  test('first administrator can be created without a password', () async {
    await service.setup(
      const SetupInput(
        business: 'Loja da Maria',
        establishment: 'Banca',
        name: 'Maria',
        username: 'maria',
      ),
    );
    final admin = service.loginUsers.single;
    expect(admin.requiresPassword, isFalse);
    expect(service.signedIn, isFalse);
    await service.login(admin.id, '');
    expect(service.can(Capability.users), isTrue);
    expect((await db.select(db.accounts).getSingle()).passwordHash, isEmpty);
    service.lock();
    await service.initialize();
    expect(service.signedIn, isFalse);
    await service.login(admin.id, '');
    final log = (await db.select(db.auditLogs).get())
        .where((e) => e.action == 'auth.login')
        .last;
    expect(jsonDecode(log.details)['method'], 'profile');
  });

  test(
    'admin can add, preserve, remove and restore a password with audit',
    () async {
      await service.setup(setup);
      await signInAdmin(service);
      await service.saveUser(
        name: 'Carlos',
        username: 'carlos',
        role: 'SELLER',
      );
      final id = service.users.firstWhere((u) => u.username == 'carlos').id;
      await service.login(id, '');
      expect(service.currentUser!.requiresPassword, isFalse);
      await signInAdmin(service);
      await service.saveUser(
        id: id,
        name: 'Carlos',
        username: 'carlos',
        role: 'SELLER',
        password: 'segredo-novo',
      );
      await service.saveUser(
        id: id,
        name: 'Carlos editado',
        username: 'carlos',
        role: 'SELLER',
        password: '',
      );
      expect(
        service.users.firstWhere((u) => u.id == id).requiresPassword,
        isTrue,
      );
      await expectLater(
        service.login(id, 'senha-errada'),
        throwsA(isA<AppError>()),
      );
      await service.login(id, 'segredo-novo');
      await signInAdmin(service);
      await service.saveUser(
        id: id,
        name: 'Carlos',
        username: 'carlos',
        role: 'SELLER',
        removePassword: true,
      );
      await service.login(id, '');
      expect(service.currentUser!.id, id);
      await signInAdmin(service);
      final changes = (await db.select(db.auditLogs).get())
          .where((e) => e.action == 'user.updated')
          .map((e) => jsonDecode(e.details));
      expect(
        changes.any(
          (e) =>
              e['passwordChanged'] == true &&
              e['after']['requiresPassword'] == false,
        ),
        isTrue,
      );
      expect(changes.toString(), isNot(contains('segredo-novo')));
      await service.saveUser(
        id: id,
        name: 'Carlos',
        username: 'carlos',
        role: 'SELLER',
        password: 'outra-senha',
      );
      await service.login(id, 'outra-senha');
      expect(service.currentUser!.requiresPassword, isTrue);
    },
  );

  test('password-free sellers cannot manage credentials and inactive profiles cannot enter', () async {
    await service.setup(setup);
    await signInAdmin(service);
    final admin = service.currentUser!;
    await service.saveUser(name: 'Carlos', username: 'carlos', role: 'SELLER');
    final seller = service.users.firstWhere((u) => u.username == 'carlos');
    await service.login(seller.id, '');
    await expectLater(
      service.saveUser(
        id: admin.id,
        name: admin.name,
        username: admin.username,
        role: 'ADMIN',
        removePassword: true,
      ),
      throwsA(isA<AppError>()),
    );
    await signInAdmin(service);
    await service.saveUser(
      id: seller.id,
      name: seller.name,
      username: seller.username,
      role: 'SELLER',
      active: false,
    );
    await expectLater(service.login(seller.id, ''), throwsA(isA<AppError>()));
    expect(service.signedIn, isFalse);
  });

  test('failed audit rolls back password removal and short passwords remain invalid', () async {
    await service.setup(setup);
    await signInAdmin(service);
    final admin = service.currentUser!;
    await expectLater(
      service.saveUser(
        name: 'Carlos',
        username: 'carlos',
        role: 'SELLER',
        password: '123',
      ),
      throwsA(isA<AppError>()),
    );
    await db.customStatement(
      "CREATE TRIGGER reject_change BEFORE INSERT ON audit_logs WHEN NEW.action = 'user.updated' BEGIN SELECT RAISE(ABORT, 'disk simulation'); END",
    );
    await expectLater(
      service.saveUser(
        id: admin.id,
        name: admin.name,
        username: admin.username,
        role: 'ADMIN',
        removePassword: true,
      ),
      throwsA(anything),
    );
    expect((await db.select(db.accounts).getSingle()).passwordHash, isNotEmpty);
    await signInAdmin(service);
    expect(service.currentUser!.requiresPassword, isTrue);
  });
}
