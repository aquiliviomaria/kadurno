import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/core/database/database.dart';
import 'package:kadurno/core/errors/app_error.dart';
import 'package:kadurno/features/foundation/foundation_service.dart';

import '../support.dart';

void main() {
  test(
    'separate stocks, financial reports, debt sources and reopen persist',
    () async {
      final dir = await Directory.systemTemp.createTemp('kadurno-isolation-');
      final file = File('${dir.path}/database.sqlite');
      var db = AppDatabase(NativeDatabase(file));
      var s = FoundationService(
        db,
        deviceId: 'isolation',
        passwords: FastPasswords(),
      );
      try {
        await s.initialize();
        await s.setup(
          const SetupInput(
            business: 'Kadurno',
            establishment: 'Loja A',
            name: 'Admin',
            username: 'admin',
            poultry: true,
          ),
        );
        await s.login(s.loginUsers.single.id, '');
        final p = await s.saveProduct(
          const ProductInput(
            name: 'Arroz',
            unit: 'kg',
            costMinor: 5000,
            priceMinor: 8000,
            initialQuantity: 25000,
          ),
        );
        final sack = await s.saveUnit(
          name: 'Saco de 25 kg',
          symbol: 'sc25',
          base: 'kg',
          factor: '25',
        );
        final converted = convertMeasure(
          1000,
          s.unitDefinition(sack),
          s.unitDefinition('kg'),
        );
        await s.purchase(
          productId: p,
          quantity: converted,
          total: 125000,
          paid: 125000,
        );
        final session = await s.openCash(0);
        final customer = await s.saveContact(name: 'Maria');
        final sale = await s.sell(
          lines: [SaleLine(p, 1500)],
          paid: 10000,
          contact: customer,
        );
        expect((await s.stock()).single['quantity'], 48500);
        final resource = await s.saveReusable('resource', {
          'name': 'Ração',
          'type': 'feed',
          'unit': 'kg',
          'price': 1000,
        });
        await s.purchaseResource(
          resource: resource,
          quantity: 25000,
          unit: 'kg',
          total: 25000,
        );
        final flock = await s.createFlock(
          name: 'Lote 1',
          birds: 10,
          cost: 10000,
        );
        await s.flockEvent(flock, kind: 'feed', resource: resource, qty: 1500);
        await s.flockEvent(flock, kind: 'count', count: 10);
        await s.flockEvent(
          flock,
          kind: 'sale',
          count: 2,
          value: 10000,
          paid: 5000,
          contact: customer,
        );
        expect((await s.stock()).single['quantity'], 48500);
        expect(
          (await s.records('resource_stock')).single.number('quantity'),
          23500,
        );
        final shop = await s.report(module: 'shop');
        expect(shop['revenue'], 12000);
        expect(shop['cogs'], 7500);
        expect(shop['receive'], 2000);
        expect((shop['users'] as List).single['revenue'], 12000);
        expect((shop['months'] as List).single['revenue'], 12000);
        final poultry = await s.report(module: 'poultry');
        expect(poultry['revenue'], 10000);
        expect(poultry['cogs'], 2300);
        expect(poultry['profit'], 7700);
        expect(poultry['cash'], -30000);
        expect(poultry['stockValue'], 32700);
        expect(poultry['receive'], 5000);
        await s.addFlockPhoto(flock, 'aW1hZ2U=', note: 'Semana 2');

        // Poultry purchases and sale do not enter the store's physical cash session.
        await s.closeCash(session, 10000, '');
        final debts = await s.generalDebts();
        expect(debts, hasLength(2));
        final debt = debts.firstWhere((d) => d.text('origin') == 'shop');
        final store = s.selectedEstablishmentId;
        await s.saveEstablishment(name: 'Loja B');
        s.selectEstablishment(
          s.establishments.firstWhere((e) => e.id != store).id,
        );
        expect((await s.debtSource(debt.id)).id, sale);
        expect(s.selectedEstablishmentId, isNot(store));
        final snap = await s.exportSnapshot();
        await s.restoreSnapshot(snap, replace: true);
        await s.login(s.loginUsers.single.id, '');
        s.selectEstablishment(store!);
        await expectLater(
          s.flockEvent(flock, kind: 'feed', resource: resource, qty: 999999),
          throwsA(isA<AppError>()),
        );
        expect(
          (await s.records('resource_stock')).single.number('quantity'),
          23500,
        );
        s.dispose();
        await db.close();
        db = AppDatabase(NativeDatabase(file));
        s = FoundationService(
          db,
          deviceId: 'isolation',
          passwords: FastPasswords(),
        );
        await s.initialize();
        await s.login(s.loginUsers.single.id, '');
        s.selectEstablishment(store);
        expect((await s.stock()).single['quantity'], 48500);
        expect(
          (await s.records('resource_stock')).single.number('quantity'),
          23500,
        );
        expect((await s.stockMovements()), hasLength(3));
        expect(s.unitDefinition(sack).factor, 25000000000);
      } finally {
        s.dispose();
        await db.close();
        await dir.delete(recursive: true);
      }
    },
  );
  test('invalid initial stock rolls back product, price history and stock together', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final s = FoundationService(
      db,
      deviceId: 'atomic',
      passwords: FastPasswords(),
    );
    try {
      await s.initialize();
      await s.setup(setup);
      await signInAdmin(s);
      await expectLater(
        s.saveProduct(
          const ProductInput(
            name: 'Unidade fraccionada',
            costMinor: 100,
            priceMinor: 200,
            initialQuantity: 1500,
          ),
        ),
        throwsA(isA<AppError>()),
      );
      expect(await s.listProducts(), isEmpty);
      expect(await s.stockMovements(), isEmpty);
    } finally {
      s.dispose();
      await db.close();
    }
  });
}
