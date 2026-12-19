import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/core/database/database.dart';
import 'package:kadurno/core/errors/app_error.dart';
import 'package:kadurno/features/foundation/foundation_service.dart';

import '../support.dart';

void main() {
  late AppDatabase db;
  late FoundationService s;
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    s = FoundationService(
      db,
      deviceId: 'revision19',
      passwords: FastPasswords(),
    );
    await s.initialize();
    await s.setup(
      const SetupInput(
        business: 'Loja',
        establishment: 'Loja',
        name: 'Admin',
        username: 'admin',
        poultry: true,
      ),
    );
    await signInAdmin(s);
  });
  tearDown(() async {
    s.dispose();
    await db.close();
  });
  Json quote(String name, String cost) => {
    'name': name,
    'mode': 'service',
    'profitMode': 'margin',
    'rounding': 'cent',
    'fields': {
      'materials': cost,
      'duration': '1',
      'margin': '20',
      'manual': '',
    },
    'ingredients': <Json>[],
    'productionUnit': 'Unidade',
  };
  test('pricing edits preserve ID, validate revision and restrict deletion with audit', () async {
    final id = await s.savePricingCalculation(quote('Entrega', '100'));
    final first = (await s.records('pricing_calculation')).single;
    final updated = await s.savePricingCalculation(
      {...quote('Entrega nova', '200'), 'deleted': true},
      id: id,
      revision: first.revision,
    );
    expect(updated, id);
    final current = (await s.records('pricing_calculation')).single;
    expect(current.revision, first.revision + 1);
    expect(current.text('name'), 'Entrega nova');
    expect(current.data.containsKey('deleted'), isFalse);
    expect(pricingFromInputs(current.data).price, 25000);
    await expectLater(
      s.savePricingCalculation(
        quote('Stale', '1'),
        id: id,
        revision: first.revision,
      ),
      throwsA(isA<AppError>()),
    );
    await s.saveUser(
      name: 'Paulo',
      username: 'paulo',
      role: 'SELLER',
      password: '',
    );
    final seller = s.users.firstWhere((u) => u.username == 'paulo');
    await s.logout();
    await s.login(seller.id, '');
    await expectLater(
      s.deleteRecord(id, current.revision, 'Teste'),
      throwsA(isA<AppError>()),
    );
    await s.logout();
    await signInAdmin(s);
    await s.deleteRecord(id, current.revision, 'Cálculo antigo');
    expect(await s.records('pricing_calculation'), isEmpty);
    expect((await s.managedRecords(deleted: true)).single.id, id);
    await expectLater(
      s.savePricingCalculation(
        quote('Repor', '10'),
        id: id,
        revision: current.revision + 1,
      ),
      throwsA(isA<AppError>()),
    );
    expect(
      s.audit.any((r) => r.action == 'pricing_calculation.updated'),
      isTrue,
    );
  });
  test(
    'sold and dead exhaust all entries and auto-close with no double spending',
    () async {
      final id = await s.createFlock(name: 'Lote', birds: 5, cost: 10000);
      await s.flockEvent(
        id,
        kind: 'in',
        count: 2,
        value: 2000,
        note: 'Nova entrada',
      );
      await s.flockEvent(id, kind: 'count', count: 7);
      await s.flockEvent(id, kind: 'sale', count: 4, value: 16000, paid: 16000);
      await s.flockEvent(id, kind: 'death', count: 3);
      final f = (await s.records('flock')).single;
      expect(
        f.number('initial') + f.number('added'),
        f.number('sold') + f.number('dead'),
      );
      expect(f.number('alive'), 0);
      expect(f.number('value'), 0);
      expect(f.data['closed'], true);
      expect(f.isClosedFlock, true);
      expect(f.number('revenue') - f.number('cost'), 4000);
      final count = (await s.records('flock_event')).length;
      for (final kind in ['sale', 'death', 'in']) {
        await expectLater(
          s.flockEvent(
            id,
            kind: kind,
            count: 1,
            value: 1000,
            paid: 1000,
            note: 'Inválido',
          ),
          throwsA(isA<AppError>()),
        );
      }
      await s.flockEvent(id, kind: 'close');
      expect((await s.records('flock_event')).length, count);
    },
  );
  test(
    'correction of final mortality reopens flock and reverses financial loss',
    () async {
      final id = await s.createFlock(name: 'Lote', birds: 2, cost: 10000);
      await s.flockEvent(id, kind: 'death', count: 2);
      expect((await s.report(module: 'poultry'))['profit'], -10000);
      final event = (await s.records('flock_event')).single;
      await s.deleteRecord(
        event.id,
        event.revision,
        'Foram vendidos, não morreram',
      );
      final f = (await s.records('flock')).single;
      expect(f.isClosedFlock, false);
      expect(f.number('alive'), 2);
      expect(f.number('dead'), 0);
      expect((await s.report(module: 'poultry'))['profit'], 0);
      await s.flockEvent(id, kind: 'count', count: 2);
      await s.flockEvent(id, kind: 'sale', count: 2, value: 15000, paid: 15000);
      expect((await s.records('flock')).single.isClosedFlock, true);
      expect((await s.report(module: 'poultry'))['profit'], 5000);
    },
  );
  test(
    'stale forms and simultaneous mortality cannot consume the same birds',
    () async {
      final id = await s.createFlock(name: 'Lote', birds: 3, cost: 3000);
      final revision = (await s.records('flock')).single.revision;
      await s.flockEvent(
        id,
        kind: 'death',
        count: 1,
        expectedRevision: revision,
      );
      await expectLater(
        s.flockEvent(id, kind: 'death', count: 1, expectedRevision: revision),
        throwsA(isA<AppError>()),
      );
      final results = await Future.wait([
        for (var i = 0; i < 2; i++)
          s
              .flockEvent(id, kind: 'death', count: 2)
              .then((_) => true, onError: (_) => false),
      ]);
      expect(results.where((ok) => ok), hasLength(1));
      final f = (await s.records('flock')).single;
      expect(f.number('dead'), 3);
      expect(f.number('alive'), 0);
      expect(f.isClosedFlock, true);
    },
  );
  test(
    'correction of a final sale restores birds, cash and debt before mortality',
    () async {
      final contact = await s.saveContact(name: 'Cliente', type: 'customer');
      final id = await s.createFlock(name: 'Lote', birds: 2, cost: 10000);
      await s.flockEvent(id, kind: 'count', count: 2);
      await s.flockEvent(
        id,
        kind: 'sale',
        count: 2,
        value: 15000,
        paid: 5000,
        contact: contact,
      );
      expect((await s.records('flock')).single.isClosedFlock, true);
      expect((await s.report(module: 'poultry'))['receive'], 10000);
      final event = (await s.records('flock_event'))
          .singleWhere((e) => e.text('kind') == 'sale');
      await s.deleteRecord(
        event.id,
        event.revision,
        'As aves morreram; venda lançada por engano',
      );
      final f = (await s.records('flock')).single;
      expect(f.number('alive'), 2);
      expect(f.number('sold'), 0);
      expect(f.number('revenue'), 0);
      expect(f.isClosedFlock, false);
      final report = await s.report(module: 'poultry');
      expect(report['receive'], 0);
      expect(report['cash'], -10000);
      await s.flockEvent(id, kind: 'death', count: 2);
      expect((await s.records('flock')).single.isClosedFlock, true);
      expect((await s.report(module: 'poultry'))['profit'], -10000);
    },
  );
  test(
    'deleted empty-history flock remains restorable with its audit',
    () async {
      final id = await s.createFlock(
        name: 'Lote incorrecto',
        birds: 10,
        cost: 10000,
      );
      final record = (await s.records('flock')).single;
      await s.deleteRecord(id, record.revision, 'Entrada errada');
      final snapshot = await s.exportSnapshot();
      await s.restoreSnapshot(snapshot, replace: true);
      await signInAdmin(s);
      expect(await s.records('flock'), isEmpty);
      expect(
        (await s.managedRecords(deleted: true)).any((r) => r.id == id),
        true,
      );
    },
  );
}
