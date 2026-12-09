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
      deviceId: 'catalog-device',
      passwords: FastPasswords(),
    );
    await service.initialize();
    await service.setup(setup);
    await signInAdmin(service);
  });
  tearDown(() async {
    service.dispose();
    await db.close();
  });
  const rice = ProductInput(
    name: 'Arroz',
    category: 'Cereais',
    code: 'arr01',
    barcode: '123456789',
    unit: 'kg',
    costMinor: 6500,
    priceMinor: 8500,
  );

  test(
    'catalogue persists category, prices and audit, and searches codes',
    () async {
      final id = await service.saveProduct(rice);
      final item = (await service.listProducts(search: 'arr01')).single;
      expect(item.product.id, id);
      expect(item.product.code, 'ARR01');
      expect(item.product.priceMinor, 8500);
      expect(item.category, 'Cereais');
      expect(await service.listProducts(search: '123456789'), hasLength(1));
      await service.saveProduct(
        const ProductInput(
          name: 'Milho',
          category: 'cereais',
          costMinor: 100,
          priceMinor: 200,
        ),
      );
      expect(await db.select(db.productCategories).get(), hasLength(1));
      expect(
        (await service.productHistory(id)).single.reason,
        'Criação do produto',
      );
      expect(service.audit.any((a) => a.action == 'product.created'), isTrue);
    },
  );

  test(
    'price updates need reason, retain history and reject stale edits',
    () async {
      final id = await service.saveProduct(rice);
      await expectLater(
        service.saveProduct(
          ProductInput(
            id: id,
            expectedRevision: 1,
            name: 'Arroz',
            costMinor: 6500,
            priceMinor: 9000,
          ),
        ),
        throwsA(isA<AppError>()),
      );
      await service.saveProduct(
        ProductInput(
          id: id,
          expectedRevision: 1,
          name: 'Arroz',
          costMinor: 6500,
          priceMinor: 9000,
          reason: 'Novo fornecedor',
        ),
      );
      final history = await service.productHistory(id);
      expect(history, hasLength(2));
      expect(history.first.oldPriceMinor, 8500);
      expect(history.first.priceMinor, 9000);
      expect(history.first.revision, 2);
      await expectLater(
        service.saveProduct(
          ProductInput(
            id: id,
            expectedRevision: 1,
            name: 'Arroz antigo',
            costMinor: 6500,
            priceMinor: 9000,
          ),
        ),
        throwsA(isA<AppError>()),
      );
      expect((await service.listProducts()).single.product.name, 'Arroz');
      await expectLater(
        db.customStatement('DELETE FROM product_price_changes'),
        throwsA(anything),
      );
      await expectLater(
        db.customStatement(
          "UPDATE product_price_changes SET reason = 'alterado'",
        ),
        throwsA(anything),
      );
    },
  );

  test(
    'duplicate identifiers, negative values and currency changes are rejected',
    () async {
      await service.saveProduct(rice);
      await expectLater(
        service.saveProduct(
          const ProductInput(
            name: 'Outro',
            code: 'ARR01',
            costMinor: 0,
            priceMinor: 1,
          ),
        ),
        throwsA(isA<AppError>()),
      );
      await expectLater(
        service.saveProduct(
          const ProductInput(
            name: 'Outro',
            barcode: '123456789',
            costMinor: 0,
            priceMinor: 1,
          ),
        ),
        throwsA(isA<AppError>()),
      );
      await expectLater(
        service.saveProduct(
          const ProductInput(name: 'Outro', costMinor: -1, priceMinor: 1),
        ),
        throwsA(isA<AppError>()),
      );
      await expectLater(
        service.saveSettings(
          name: 'Loja',
          currency: 'USD',
          rounding: 'cent',
          commercial: true,
          poultry: false,
          finance: true,
          autoLockMinutes: 5,
        ),
        throwsA(isA<AppError>()),
      );
      expect(service.business!.currency, 'MZN');
      expect(await service.listProducts(), hasLength(1));
    },
  );

  test('deactivation preserves records and allows reactivation', () async {
    final id = await service.saveProduct(rice);
    await service.saveProduct(
      ProductInput(
        id: id,
        expectedRevision: 1,
        name: rice.name,
        costMinor: rice.costMinor,
        priceMinor: rice.priceMinor,
        active: false,
      ),
    );
    expect(await service.listProducts(), isEmpty);
    expect(await service.listProducts(includeInactive: true), hasLength(1));
    expect(await service.productHistory(id), hasLength(1));
    await service.saveProduct(
      ProductInput(
        id: id,
        expectedRevision: 2,
        name: rice.name,
        costMinor: rice.costMinor,
        priceMinor: rice.priceMinor,
      ),
    );
    expect(await service.listProducts(), hasLength(1));
  });

  test(
    'seller can consult but cannot edit or read price history without grant',
    () async {
      final id = await service.saveProduct(rice);
      await service.saveUser(
        name: 'Carlos',
        username: 'carlos',
        role: 'SELLER',
        password: 'vendedor123',
      );
      final seller = service.users.firstWhere((u) => u.username == 'carlos');
      await service.logout();
      await service.login(seller.id, 'vendedor123');
      expect(await service.listProducts(), hasLength(1));
      await expectLater(service.saveProduct(rice), throwsA(isA<AppError>()));
      await expectLater(service.productHistory(id), throwsA(isA<AppError>()));
      service.lock();
      await expectLater(service.listProducts(), throwsA(isA<AppError>()));
    },
  );

  test(
    'audit failure rolls back product, category and price history together',
    () async {
      await db.customStatement(
        "CREATE TRIGGER reject_product_audit BEFORE INSERT ON audit_logs WHEN NEW.action = 'product.created' BEGIN SELECT RAISE(ABORT, 'write failure'); END",
      );
      await expectLater(service.saveProduct(rice), throwsA(anything));
      expect(await db.select(db.products).get(), isEmpty);
      expect(await db.select(db.productCategories).get(), isEmpty);
      expect(await db.select(db.productPriceChanges).get(), isEmpty);
    },
  );

  test(
    'poultry keeps resources catalogue; finance-only blocks products',
    () async {
      await service.saveSettings(
        name: 'Avicultura',
        currency: 'MZN',
        rounding: 'cent',
        commercial: false,
        poultry: true,
        finance: true,
        autoLockMinutes: 5,
      );
      expect(await service.listProducts(), isEmpty);
      await service.saveProduct(rice);
      expect(await service.listProducts(), hasLength(1));
      await service.saveSettings(
        name: 'Finanças',
        currency: 'MZN',
        rounding: 'cent',
        commercial: false,
        poultry: false,
        finance: true,
        autoLockMinutes: 5,
      );
      await expectLater(service.listProducts(), throwsA(isA<AppError>()));
      await expectLater(service.saveProduct(rice), throwsA(isA<AppError>()));
    },
  );
}
