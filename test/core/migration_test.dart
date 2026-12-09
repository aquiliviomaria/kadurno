import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/core/database/database.dart';
import 'package:kadurno/features/foundation/foundation_service.dart';

import '../support.dart';

void main() {
  test('v1 to v3 preserves business, credentials and audit and adds usable catalogue', () async {
    final fixture = File('test/fixtures/schema_v1.sql').readAsStringSync();
    final db = AppDatabase(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute(fixture);
          raw.execute(
            "INSERT INTO businesses(id,name,created_at) VALUES('b','Negócio v1',1700000000)",
          );
          raw.execute(
            "INSERT INTO accounts(id,business_id,name,username,role,password_hash,created_at) VALUES('u','b','Admin','admin','ADMIN','test-hash:321-oderges',1700000000)",
          );
          raw.execute(
            "INSERT INTO establishments(id,business_id,name,created_at) VALUES('s','b','Loja v1',1700000000)",
          );
          raw.execute(
            "INSERT INTO devices(id,business_id,created_at) VALUES('migration-device','b',1700000000)",
          );
          raw.execute(
            "INSERT INTO audit_logs(id,business_id,user_id,device_id,action,entity_id,details,created_at) VALUES('a','b','u','migration-device','business.created','b','{}',1700000000)",
          );
        },
      ),
    );
    final service = FoundationService(
      db,
      deviceId: 'migration-device',
      passwords: FastPasswords(),
    );
    addTearDown(() async {
      service.dispose();
      await db.close();
    });
    await service.initialize();
    expect(service.business!.name, 'Negócio v1');
    expect(
      (await db.customSelect('PRAGMA user_version').getSingle()).read<int>(
        'user_version',
      ),
      3,
    );
    expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
    await service.login('u', 'segredo-123');
    expect(service.establishments.single.name, 'Loja v1');
    expect(service.audit.any((a) => a.id == 'a'), isTrue);
    await service.saveProduct(
      const ProductInput(
        name: 'Produto após migração',
        costMinor: 100,
        priceMinor: 150,
      ),
    );
    expect(await service.listProducts(), hasLength(1));
    await expectLater(
      db.customStatement('DELETE FROM audit_logs'),
      throwsA(anything),
    );
    await expectLater(
      db.customStatement('DELETE FROM product_price_changes'),
      throwsA(anything),
    );
  });
}
