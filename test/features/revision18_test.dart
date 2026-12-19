import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/core/database/database.dart';
import 'package:kadurno/core/errors/app_error.dart';
import 'package:kadurno/features/foundation/foundation_service.dart';
import 'package:kadurno/features/data/sync_merge.dart';

import '../support.dart';

void main() {
  late AppDatabase db;
  late FoundationService s;
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    s = FoundationService(
      db,
      deviceId: 'maria-device',
      passwords: FastPasswords(),
    );
    await s.initialize();
    await s.setup(
      const SetupInput(
        business: 'Kadurno',
        establishment: 'Loja',
        name: 'Maria',
        username: 'aquilivio',
        password: 'segredo-123',
        poultry: true,
      ),
    );
    await signInAdmin(s);
  });
  tearDown(() async {
    s.dispose();
    await db.close();
  });
  test(
    'admin-only activation and deletion; financial reversal preserves audit',
    () async {
      final admin = s.currentUser!.id;
      final product = await s.saveProduct(
        const ProductInput(
          name: 'Pão',
          unit: 'unit',
          costMinor: 100,
          priceMinor: 200,
          initialQuantity: 10000,
        ),
      );
      final sale = await s.sell(lines: [SaleLine(product, 2000)], paid: 400);
      await s.saveUser(
        name: 'Paulo',
        username: 'paulo',
        role: 'SELLER',
        grants: {
          Capability.settings,
          Capability.establishments,
          Capability.finance,
        },
      );
      final seller = s.users.singleWhere((u) => u.username == 'paulo').id;
      await s.login(seller, '');
      final record = (await s.records('sale')).single;
      await expectLater(
        s.deleteRecord(sale, record.revision, 'Erro'),
        throwsA(isA<AppError>()),
      );
      await expectLater(
        s.saveSettings(
          name: s.business!.name,
          currency: 'MZN',
          rounding: 'cent',
          commercial: false,
          poultry: true,
          finance: true,
          autoLockMinutes: 5,
        ),
        throwsA(isA<AppError>()),
      );
      await expectLater(
        s.saveEstablishment(name: 'Loja desactivada', active: false),
        throwsA(isA<AppError>()),
      );
      await s.login(admin, setup.password);
      await s.deleteRecord(sale, record.revision, 'Venda duplicada');
      expect(await s.records('sale'), isEmpty);
      expect((await s.stock()).single['quantity'], 10000);
      expect(
        (await s.managedRecords(deleted: true)).any((r) => r.id == sale),
        true,
      );
      expect(s.audit.any((a) => a.action == 'sale.deleted'), true);
      final sums = await db
          .customSelect(
            'SELECT SUM(revenue_minor) AS revenue FROM business_ledger',
          )
          .getSingle();
      expect(sums.data['revenue'], 0);
    },
  );
  test('mortality reversal restores lot and keeps original event', () async {
    final flock = await s.createFlock(name: 'Lote A', birds: 20, cost: 10000);
    await s.flockEvent(flock, kind: 'death', count: 2, note: 'Registo errado');
    final event = (await s.records('flock_event')).single;
    final lot = (await s.records('flock')).single;
    await s.updateRecordDetails(
      lot.id,
      lot.revision,
      'Lote renomeado',
      'Observação posterior',
    );
    await s.deleteRecord(event.id, event.revision, 'Correcção');
    expect((await s.records('flock')).single.number('alive'), 20);
    expect((await s.records('flock')).single.number('dead'), 0);
    expect((await s.records('flock')).single.text('name'), 'Lote renomeado');
    expect(await s.records('flock_event'), isEmpty);
    expect(s.audit.any((a) => a.action == 'flock_event.deleted'), true);
  });
  test('nearby sync compares both sides, combines sales, survives retry and enforces role', () async {
    final remoteDb = AppDatabase(NativeDatabase.memory());
    var peer = FoundationService(
      remoteDb,
      deviceId: 'paulo-device',
      passwords: FastPasswords(),
    );
    addTearDown(() async {
      peer.dispose();
      await remoteDb.close();
    });
    await peer.initialize();
    await s.saveUser(
      name: 'Paulo',
      username: 'paulo',
      role: 'SELLER',
      grants: {Capability.poultry},
    );
    final paulo = s.users.singleWhere((u) => u.username == 'paulo').id;
    final product = await s.saveProduct(
      const ProductInput(
        name: 'Arroz',
        unit: 'kg',
        costMinor: 100,
        priceMinor: 200,
        initialQuantity: 20000,
      ),
    );
    final flock = await s.createFlock(name: 'Lote A', birds: 20, cost: 10000);
    Future<void> exchange() async {
      final request = await peer.prepareSync(s.deviceId, paulo, s.business!.id);
      final response = await s.acceptSync(request, paulo);
      final retry = await s.acceptSync(request, paulo);
      expect(syncEqual(response, retry), true);
      await peer.finishSync(request, response, s.deviceId);
    }

    await exchange();
    expect(peer.loginUsers.map((u) => u.id), [paulo]);
    await expectLater(
      peer.login(s.currentUser!.id, ''),
      throwsA(isA<AppError>()),
    );
    await peer.login(paulo, '');
    final customer = await peer.saveContact(name: 'Cliente remoto');
    await peer.sell(
      lines: [SaleLine(product, 2000)],
      paid: 100,
      contact: customer,
    );
    await peer.flockEvent(flock, kind: 'death', count: 1);
    await s.sell(lines: [SaleLine(product, 1000)], paid: 200);
    await s.saveContact(name: 'Cliente da Maria');
    await exchange();
    expect((await s.records('sale')).length, 2);
    expect((await peer.records('sale')).length, 2);
    expect((await s.stock()).single['quantity'], 17000);
    expect((await peer.stock()).single['quantity'], 17000);
    expect((await s.records('flock')).single.number('alive'), 19);
    await peer.flockEvent(flock, kind: 'death', count: 19);
    expect((await peer.records('flock')).single.isClosedFlock, true);
    await exchange();
    expect((await s.records('flock')).single.data['closed'], true);
    expect((await peer.records('flock')).single.data['closed'], true);
    expect((await peer.records('contact')).length, 2);
    expect(
      (await s.generalDebts()).single.number('total') -
          (await s.generalDebts()).single.number('paid'),
      300,
    );
    await exchange(); // no duplicate sales, payments or inventory after repeated sync
    expect((await s.records('sale')).length, 2);
    expect((await s.stock()).single['quantity'], 17000);
    peer.dispose();
    peer = FoundationService(
      remoteDb,
      deviceId: 'paulo-device',
      passwords: FastPasswords(),
    );
    await peer.initialize();
    expect(peer.loginUsers.map((u) => u.id), [paulo]);
    await peer.login(paulo, '');
    await exchange();
    expect((await peer.records('sale')).length, 2);
    final local = (await peer.records('contact'))
        .firstWhere((r) => r.id == customer);
    final adminCopy = (await s.records('contact'))
        .firstWhere((r) => r.id == customer);
    await peer.saveContact(
      id: customer,
      revision: local.revision,
      name: 'Nome do Paulo',
    );
    await s.saveContact(
      id: customer,
      revision: adminCopy.revision,
      name: 'Nome da Maria',
    );
    final request = await peer.prepareSync(s.deviceId, paulo, s.business!.id);
    await expectLater(
      s.acceptSync(request, paulo),
      throwsA(isA<SyncConflict>()),
    );
    expect(
      (await s.records('contact'))
          .firstWhere((r) => r.id == customer)
          .text('name'),
      'Nome da Maria',
    );
    expect(
      (await peer.records('contact'))
          .firstWhere((r) => r.id == customer)
          .text('name'),
      'Nome do Paulo',
    );
    await peer.abandonPendingSync(s.deviceId);
    final conflicted = (await peer.records('contact'))
        .firstWhere((r) => r.id == customer);
    await peer.saveContact(
      id: customer,
      revision: conflicted.revision,
      name: 'Nome da Maria',
    );
    await exchange();
    expect(
      (await peer.records('contact'))
          .firstWhere((r) => r.id == customer)
          .text('name'),
      'Nome da Maria',
    );
    expect((await s.records('sale')).length, 2);
    // Edits made while the response travels must survive a failed local merge.
    final hostContact = (await s.records('contact'))
        .firstWhere((r) => r.id == customer);
    await s.saveContact(
      id: customer,
      revision: hostContact.revision,
      name: 'Maria final',
    );
    final travelling = await peer.prepareSync(
      s.deviceId,
      paulo,
      s.business!.id,
    );
    final committed = await s.acceptSync(travelling, paulo);
    var peerContact = (await peer.records('contact'))
        .firstWhere((r) => r.id == customer);
    await peer.saveContact(
      id: customer,
      revision: peerContact.revision,
      name: 'Paulo durante a troca',
    );
    await expectLater(
      peer.finishSync(travelling, committed, s.deviceId),
      throwsA(isA<SyncConflict>()),
    );
    final pending = await peer.prepareSync(s.deviceId, paulo, s.business!.id);
    expect(pending['request'], travelling['request']);
    expect(
      (await peer.records('contact'))
          .firstWhere((r) => r.id == customer)
          .text('name'),
      'Paulo durante a troca',
    );
    peerContact = (await peer.records('contact'))
        .firstWhere((r) => r.id == customer);
    await peer.saveContact(
      id: customer,
      revision: peerContact.revision,
      name: 'Maria final',
    );
    await peer.finishSync(
      pending,
      await s.acceptSync(pending, paulo),
      s.deviceId,
    );
    await exchange();
    expect(
      (await peer.records('contact'))
          .firstWhere((r) => r.id == customer)
          .text('name'),
      'Maria final',
    );
    expect((await s.records('sale')).length, 2);
  });
  test(
    'administrator backup restoration clears obsolete local pairing',
    () async {
      await s.saveUser(
        name: 'Paulo',
        username: 'paulo',
        role: 'ADMIN',
        grants: {},
      );
      final paulo = s.users.singleWhere((u) => u.username == 'paulo').id;
      final peerDb = AppDatabase(NativeDatabase.memory());
      final peer = FoundationService(
        peerDb,
        deviceId: 'restore-peer',
        passwords: FastPasswords(),
      );
      addTearDown(() async {
        peer.dispose();
        await peerDb.close();
      });
      await peer.initialize();
      final request = await peer.prepareSync(s.deviceId, paulo, s.business!.id);
      await peer.finishSync(
        request,
        await s.acceptSync(request, paulo),
        s.deviceId,
      );
      await peer.login(paulo, '');
      expect(peer.loginUsers, hasLength(1));
      await peer.restoreSnapshot(await s.exportSnapshot(), replace: true);
      expect(peer.loginUsers, hasLength(2));
      expect(await peer.lastSyncTime(), isNull);
      expect(peer.signedIn, false);
    },
  );
}
