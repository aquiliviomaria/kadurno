import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/core/database/database.dart';
import 'package:kadurno/core/errors/app_error.dart';
import 'package:kadurno/features/foundation/foundation_service.dart';

import '../support.dart';

void main() {
  late AppDatabase db;
  late FoundationService s;
  late String product, person;
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    s = FoundationService(db, deviceId: 'ops', passwords: FastPasswords());
    await s.initialize();
    await s.setup(
      const SetupInput(
        business: 'Loja',
        establishment: 'Banca',
        name: 'Admin',
        username: 'admin',
        password: 'segredo-123',
        poultry: true,
      ),
    );
    await signInAdmin(s);
    product = await s.saveProduct(
      const ProductInput(
        name: 'Arroz',
        unit: 'kg',
        costMinor: 100,
        priceMinor: 200,
      ),
    );
    person = await s.saveContact(name: 'Maria');
  });
  tearDown(() async {
    s.dispose();
    await db.close();
  });
  test(
    'weighted inventory, partial credit, repayment and return conserve profit',
    () async {
      await s.purchase(
        productId: product,
        quantity: 10000,
        total: 1000,
        paid: 1000,
      );
      await s.purchase(
        productId: product,
        quantity: 10000,
        total: 3000,
        paid: 3000,
      );
      final id = await s.sell(
        lines: [SaleLine(product, 5000)],
        paid: 300,
        contact: person,
      );
      var r = await s.report();
      expect(r['revenue'], 1000);
      expect(r['cogs'], 1000);
      expect(r['receive'], 700);
      expect(r['stockValue'], 3000);
      await s.payDebt((await s.records('debt')).single.id, 200);
      r = await s.report();
      expect(r['revenue'], 1000);
      expect(r['receive'], 500);
      await s.returnSale(id, product, 3000, 'Devolução');
      r = await s.report();
      expect(r['revenue'], 400);
      expect(r['cogs'], 400);
      expect(r['receive'], 0);
      expect(r['stockValue'], 3600);
      expect(r['cash'], -3600);
    },
  );
  test('expired batches block sale and transaction rolls back', () async {
    await s.purchase(
      productId: product,
      quantity: 1000,
      total: 100,
      paid: 100,
      expires: '2000-01-01',
    );
    final before = (await s.exportSnapshot())['tables'];
    await expectLater(
      s.sell(lines: [SaleLine(product, 1000)], paid: 200),
      throwsA(isA<AppError>()),
    );
    expect((await s.stock()).single['quantity'], 1000);
    expect(await s.records('sale'), isEmpty);
    expect(
      ((await s.exportSnapshot())['tables'] as Map)['business_ledger'],
      (before as Map)['business_ledger'],
    );
  });
  test(
    'cash change and electronic payments are separated at closing',
    () async {
      await s.purchase(
        productId: product,
        quantity: 10000,
        total: 1000,
        paid: 1000,
      );
      final session = await s.openCash(500);
      await s.sell(lines: [SaleLine(product, 1000)], paid: 1000);
      await s.sell(
        lines: [SaleLine(product, 1000)],
        paid: 200,
        method: 'mpesa',
      );
      expect(
        (await s.records('sale')).any((r) => r.number('change') == 800),
        isTrue,
      );
      await s.closeCash(session, 700, '');
      expect((await s.records('cash_session')).single.number('difference'), 0);
    },
  );
  test(
    'flock requires count, consumes feed inventory and balances remaining cost',
    () async {
      await s.purchase(
        productId: product,
        quantity: 10000,
        total: 1000,
        paid: 1000,
      );
      final feed = await s.saveReusable('resource', {
        'name': 'Ração',
        'type': 'feed',
        'product': product,
      });
      await s.purchaseResource(
        resource: feed,
        quantity: 10000,
        unit: 'kg',
        total: 1000,
      );
      final flock = await s.createFlock(name: 'Lote A', birds: 10, cost: 900);
      await s.flockEvent(flock, kind: 'feed', resource: feed, qty: 1000);
      await s.flockEvent(flock, kind: 'death', count: 2);
      await expectLater(
        s.flockEvent(flock, kind: 'sale', count: 4, value: 1000, paid: 1000),
        throwsA(isA<AppError>()),
      );
      await s.flockEvent(flock, kind: 'count', count: 8);
      await s.flockEvent(
        flock,
        kind: 'sale',
        count: 4,
        value: 1000,
        paid: 500,
        contact: person,
      );
      final f = (await s.records('flock')).single;
      expect(f.number('alive'), 4);
      expect(f.number('value'), 500);
      expect(f.number('cost'), 1000);
      final r = await s.report();
      expect(r['cogs'], 500);
      expect(r['profit'], 500);
      expect(r['receive'], 500);
    },
  );
  test(
    'CSV bulk failure is atomic, and snapshot restore retains operations',
    () async {
      await expectLater(
        s.importProducts([
          const ProductInput(
            name: 'Bom',
            code: 'DUP',
            costMinor: 1,
            priceMinor: 2,
          ),
          const ProductInput(
            name: 'Repetido',
            code: 'DUP',
            costMinor: 1,
            priceMinor: 2,
          ),
        ]),
        throwsA(isA<AppError>()),
      );
      expect(await s.listProducts(), hasLength(1));
      await s.purchase(
        productId: product,
        quantity: 1000,
        total: 100,
        paid: 100,
      );
      final snap = await s.exportSnapshot();
      final other = AppDatabase(NativeDatabase.memory());
      final receiver = FoundationService(
        other,
        deviceId: 'receiver',
        passwords: FastPasswords(),
      );
      await receiver.initialize();
      await receiver.restoreSnapshot(snap);
      expect(receiver.configured, isTrue);
      expect(receiver.signedIn, isFalse);
      await signInAdmin(receiver);
      expect((await receiver.stock()).single['quantity'], 1000);
      expect(
        await other.customSelect('PRAGMA foreign_key_check').get(),
        isEmpty,
      );
      receiver.dispose();
      await other.close();
    },
  );
  test(
    'malformed restore rolls back original database and immutable triggers',
    () async {
      final snap = await s.exportSnapshot();
      (((snap['tables'] as Map)['products'] as List).first
              as Map)['category_id'] =
          'missing-category';
      await expectLater(
        s.restoreSnapshot(snap, replace: true),
        throwsA(anything),
      );
      expect((await s.listProducts()).single.product.id, product);
      await expectLater(
        db.customStatement('DELETE FROM audit_logs'),
        throwsA(anything),
      );
    },
  );
}
