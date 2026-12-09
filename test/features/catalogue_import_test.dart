import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/core/database/database.dart';
import 'package:kadurno/features/data/catalogue_import.dart';
import 'package:kadurno/features/foundation/foundation_service.dart';

import '../support.dart';

void main() {
  test('import preserves unmapped fields and uses configured margin for new products', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final service = FoundationService(
      db,
      deviceId: 'import',
      passwords: FastPasswords(),
    );
    addTearDown(() async {
      service.dispose();
      await db.close();
    });
    await service.initialize();
    await service.setup(setup);
    await signInAdmin(service);
    await service.saveProduct(
      const ProductInput(
        name: 'Arroz',
        code: 'A',
        barcode: '123',
        unit: 'kg',
        category: 'Cereais',
        description: 'Nota existente',
        active: false,
        costMinor: 100,
        priceMinor: 200,
        minimum: 2000,
        margin: 800,
      ),
    );
    final existing = await service.listProducts(includeInactive: true);
    final update = importProductRow(
      ['A', 'Arroz', '1', '3'],
      {'codigo': '0', 'nome': '1', 'custo': '2', 'preco': '3'},
      existing,
      defaultMargin: 900,
    );
    await service.importProducts([update]);
    final item = (await service.listProducts(includeInactive: true)).single;
    expect(item.product.priceMinor, 300);
    expect(item.product.active, isFalse);
    expect(item.product.barcode, '123');
    expect(item.product.description, 'Nota existente');
    expect(item.category, 'Cereais');
    expect(item.metadata['minimum'], 2000);
    expect(item.metadata['margin'], 800);
    final fresh = importProductRow(
      ['Pão', '1', '2'],
      {'nome': '0', 'custo': '1', 'preco': '2'},
      [],
      defaultMargin: 900,
    );
    expect(fresh.margin, 900);
  });
}
