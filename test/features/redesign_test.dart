import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/core/database/database.dart';
import 'package:kadurno/core/errors/app_error.dart';
import 'package:kadurno/core/money/money.dart';
import 'package:kadurno/features/foundation/foundation_service.dart';

import '../support.dart';

void main() {
  late AppDatabase db;
  late FoundationService s;
  late String product, person;
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    s = FoundationService(db, deviceId: 'redesign', passwords: FastPasswords());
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
        name: 'Peixe',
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
    'mixed payments return cash change and record revenue only once',
    () async {
      await s.purchase(
        productId: product,
        quantity: 10000,
        total: 1000,
        paid: 1100,
        transport: 200,
        discount: 100,
      );
      final session = await s.openCash(500);
      final id = await s.sell(
        lines: [SaleLine(product, 2000)],
        paid: 700,
        payments: const [SalePayment('cash', 500), SalePayment('mpesa', 200)],
      );
      final sale = (await s.records('sale')).single;
      expect(sale.number('change'), 300);
      expect(sale.number('paid'), 400);
      final report = await s.report();
      expect(report['revenue'], 400);
      expect(report['cogs'], 220);
      final p = (await s.records('purchase')).single;
      expect(p.number('total'), 1100);
      expect(p.number('unitCost'), 110);
      await s.closeCash(session, 700, '');
      await s.returnSale(id, product, 1000, 'Devolução', refundMethod: 'mpesa');
      expect((await s.report())['revenue'], 200);
      await expectLater(
        s.sell(
          lines: [SaleLine(product, 1000)],
          paid: 300,
          payments: const [SalePayment('mpesa', 300)],
        ),
        throwsA(isA<AppError>()),
      );
      expect(await s.records('sale'), hasLength(1));
      final snap = await s.exportSnapshot();
      await s.restoreSnapshot(snap, replace: true);
      await signInAdmin(s);
      expect((await s.records('sale')).single.text('method'), 'mixed');
    },
  );
  test(
    'shop dashboard separates poultry, receipts, expenses and withdrawals',
    () async {
      await s.purchase(
        productId: product,
        quantity: 10000,
        total: 1000,
        paid: 1000,
      );
      await s.sell(
        lines: [SaleLine(product, 2000)],
        paid: 100,
        contact: person,
      );
      await s.payDebt((await s.records('debt')).single.id, 50);
      await s.financeEntry(kind: 'expense', value: 20, description: 'Energia');
      await s.financeEntry(kind: 'owner_out', value: 30, description: 'Casa');
      final flock = await s.createFlock(name: 'Lote', birds: 10, cost: 1000);
      await s.flockEvent(flock, kind: 'count', count: 10);
      await s.flockEvent(flock, kind: 'sale', count: 1, value: 200, paid: 200);
      final now = DateTime.now();
      final r = await s.shopSummary(
        now.subtract(const Duration(days: 1)),
        now.add(const Duration(days: 1)),
      );
      expect(r['revenue'], 400);
      expect(r['sales'], 1);
      expect(r['received'], 150);
      expect(r['profit'], 180);
      expect(r['withdrawals'], 30);
      expect(r['cash'], -900);
      expect(r['receive'], 250);
      expect(
        (await s.shopSummary(DateTime(2000), DateTime(2001)))['revenue'],
        0,
      );
    },
  );
  test(
    'central debts keep payments in original store without new revenue',
    () async {
      final store = s.selectedEstablishmentId;
      final id = await s.registerDebt(
        contact: person,
        description: 'Dívida antiga',
        total: 500,
        paid: 100,
        origin: 'shop',
      );
      expect((await s.report())['cash'], 0);
      await s.saveEstablishment(name: 'Segunda banca');
      s.selectEstablishment(
        s.establishments.firstWhere((e) => e.id != store).id,
      );
      await s.payDebt(id, 200, method: 'mpesa', date: '2026-12-09');
      final debt = (await s.generalDebts()).single;
      expect(debt.storeId, store);
      expect(debt.number('paid'), 300);
      final history = (await s.debtHistory(id)).single;
      expect(history.text('user'), 'Admin');
      expect(history.text('date'), '2026-12-09');
      expect(history.storeId, store);
      expect((await s.report())['cash'], 0);
      s.selectEstablishment(store!);
      expect((await s.report())['cash'], 200);
      expect((await s.report())['revenue'], 0);
      await s.payDebt(id, 200);
      expect((await s.generalDebts()).single.number('paid'), 500);
      await expectLater(s.payDebt(id, 1), throwsA(isA<AppError>()));
    },
  );
  test(
    'flock entries require reasons and preserve reusable photos in backups',
    () async {
      final flock = await s.createFlock(
        name: 'Lote',
        birds: 10,
        cost: 1000,
        photo: 'aW1hZ2U=',
        notes: 'Quintal',
      );
      await expectLater(
        s.flockEvent(flock, kind: 'in', count: 2, value: 200),
        throwsA(isA<AppError>()),
      );
      await s.flockEvent(
        flock,
        kind: 'in',
        count: 2,
        value: 200,
        note: 'Compra adicional',
      );
      await s.flockEvent(flock, kind: 'death', count: 1);
      await s.flockEvent(
        flock,
        kind: 'other_out',
        count: 1,
        note: 'Consumo familiar',
      );
      final f = (await s.records('flock')).single;
      expect(f.number('alive'), 10);
      expect(f.number('added'), 2);
      expect(f.number('out'), 1);
      expect(f.number('cost'), 1200);
      expect((await s.photoReferences()).single, ('Lote', 'aW1hZ2U='));
      final snap = await s.exportSnapshot();
      await s.restoreSnapshot(snap, replace: true);
      await signInAdmin(s);
      expect((await s.records('flock')).single.text('notes'), 'Quintal');
    },
  );
  test(
    'custom units convert exactly, persist and cannot reinterpret old stock',
    () async {
      final sack = await s.saveUnit(
        name: 'Saco de 25 kg',
        symbol: 'sc25',
        base: 'kg',
        factor: '25',
      );
      expect(
        convertMeasure(1000, s.unitDefinition(sack), s.unitDefinition('g')),
        25000000,
      );
      final p = await s.saveProduct(
        ProductInput(
          name: 'Arroz em saco',
          unit: sack,
          costMinor: 2500,
          priceMinor: 5000,
        ),
      );
      await s.purchase(productId: p, quantity: 1000, total: 2500, paid: 2500);
      final q = convertMeasure(
        450000,
        s.unitDefinition('g'),
        s.unitDefinition(sack),
      );
      expect(q, 18);
      await s.sell(lines: [SaleLine(p, q)], paid: 90);
      expect(
        (await s.stock()).firstWhere((r) => r['id'] == p)['quantity'],
        982,
      );
      final item = (await s.listProducts())
          .firstWhere((r) => r.product.id == p)
          .product;
      await expectLater(
        s.saveProduct(
          ProductInput(
            id: p,
            expectedRevision: item.revision,
            name: item.name,
            unit: 'kg',
            costMinor: 2500,
            priceMinor: 5000,
          ),
        ),
        throwsA(isA<AppError>()),
      );
      final snap = await s.exportSnapshot();
      await s.restoreSnapshot(snap, replace: true);
      await signInAdmin(s);
      expect(
        (await s.listProducts())
            .firstWhere((r) => r.product.id == p)
            .product
            .unit,
        sack,
      );
      expect(s.unitDefinition(sack).factor, 25000000000);
      expect(
        () =>
            convertMeasure(1000, s.unitDefinition('kg'), s.unitDefinition('l')),
        throwsA(isA<AppError>()),
      );
      final a = await s.saveUnit(
        name: 'Cesto',
        symbol: 'cst',
        category: 'Embalagem',
      );
      final b = await s.saveUnit(
        name: 'Fardo',
        symbol: 'frd',
        category: 'Embalagem',
      );
      expect(
        () => convertMeasure(1000, s.unitDefinition(a), s.unitDefinition(b)),
        throwsA(isA<AppError>()),
      );
    },
  );
  test('pricing rounds only after total costs and fractional quantity', () {
    final quote = priceQuote(
      totalMinor: 10000,
      quantityMilli: 3000,
      basisPoints: 2000,
      markup: false,
      rounding: PriceRounding.cent,
    );
    expect(quote.minimum.minor, 3334);
    expect(quote.recommended.minor, 4167);
    final markup = priceQuote(
      totalMinor: 10000,
      quantityMilli: 1000,
      basisPoints: 2000,
      markup: true,
      rounding: PriceRounding.cent,
    );
    expect(markup.recommended.minor, 12000);
  });
}
