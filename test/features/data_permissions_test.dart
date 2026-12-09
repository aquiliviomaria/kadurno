import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/core/database/database.dart';
import 'package:kadurno/core/errors/app_error.dart';
import 'package:kadurno/features/foundation/foundation_service.dart';

import '../support.dart';

void main() {
  test(
    'a seller can sell but cannot export, replace or administer stock',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      final service = FoundationService(
        db,
        deviceId: 'permissions',
        passwords: FastPasswords(),
      );
      addTearDown(() async {
        service.dispose();
        await db.close();
      });
      await service.initialize();
      await service.setup(setup);
      await signInAdmin(service);
      final product = await service.saveProduct(
        const ProductInput(name: 'Pão', costMinor: 500, priceMinor: 1000),
      );
      await service.purchase(
        productId: product,
        quantity: 5000,
        total: 2500,
        paid: 2500,
      );
      final copy = await service.exportSnapshot();
      await service.saveUser(
        name: 'Carlos',
        username: 'carlos',
        role: 'SELLER',
        grants: {Capability.settings},
      );
      final seller = service.loginUsers.firstWhere(
        (u) => u.username == 'carlos',
      );
      await service.logout();
      await service.login(seller.id, '');
      await service.sell(lines: [SaleLine(product, 1000)], paid: 1000);
      expect((await service.records('sale')).single.text('user'), 'Carlos');
      await expectLater(service.exportSnapshot(), throwsA(isA<AppError>()));
      await expectLater(
        service.restoreSnapshot(copy, replace: true),
        throwsA(isA<AppError>()),
      );
      await expectLater(
        service.purchase(
          productId: product,
          quantity: 1000,
          total: 500,
          paid: 500,
        ),
        throwsA(isA<AppError>()),
      );
      expect((await service.stock()).single['quantity'], 4000);
    },
  );
}
