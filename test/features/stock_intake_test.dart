import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/core/database/database.dart';
import 'package:kadurno/core/errors/app_error.dart';
import 'package:kadurno/features/foundation/foundation_service.dart';
import 'package:kadurno/features/operations/stock_intake_draft.dart';
import 'package:kadurno/features/products/scan_gate.dart';

import '../support.dart';

void main() {
  test('camera frames count once; another identical item requires deliberate rearming', () {
    final gate = ScanGate();
    expect(gate.accept('chip-10'), isTrue);
    expect(gate.accept('chip-20'), isFalse);
    gate.complete();
    for (var i = 0; i < 120; i++) {
      expect(gate.accept('chip-10'), isFalse);
    }
    gate.rearm();
    expect(gate.accept('chip-10'), isTrue);
    gate.complete();
    expect(gate.accept('chip-20'), isTrue);
  });

  test('120 chips become five purchase lines, commit once and survive reopen and backup', () async {
    final dir = await Directory.systemTemp.createTemp('kadurno-bulk-');
    final file = File('${dir.path}/db.sqlite');
    var db = AppDatabase(NativeDatabase(file));
    var s = FoundationService(db, deviceId: 'bulk', passwords: FastPasswords());
    try {
      await s.initialize();
      await s.setup(setup);
      await signInAdmin(s);
      final quantities = [30, 25, 20, 25, 20];
      final names = [
        'Vodacom 10 MT',
        'Vodacom 20 MT',
        'Movitel 10 MT',
        'Tmcel 10 MT',
        'Vodacom 50 MT',
      ];
      for (var i = 0; i < names.length; i++) {
        await s.saveProduct(
          ProductInput(
            name: names[i],
            barcode: 'chip-$i',
            costMinor: 500,
            priceMinor: 1000,
          ),
        );
      }
      final draft = StockIntakeDraft();
      for (var round = 0; round < 30; round++) {
        for (var i = 0; i < names.length; i++) {
          if (round < quantities[i]) {
            draft.include((await s.findBarcode('chip-$i'))!);
          }
        }
      }
      expect(draft.lines.length, 5);
      expect(
        draft.lines.map((l) => l.quantity),
        quantities.map((q) => q * 1000),
      );
      expect((await s.stock()).every((p) => p['quantity'] == 0), isTrue);
      final inputs = draft.lines.map((l) => l.input(s)).toList();
      final results = await Future.wait(
        List.generate(
          2,
          (_) => s.confirmStockIntake(
            requestId: draft.requestId,
            establishment: s.selectedEstablishmentId!,
            lines: inputs,
          ),
        ),
      );
      expect(results.toSet().length, 1);
      expect((await s.records('purchase')).length, 5);
      expect((await s.stockMovements()).length, 5);
      expect((await s.records('stock_intake')).single.number('total'), 60000);
      expect(
        (await s.stock()).fold<int>(0, (q, p) => q + amount(p, 'quantity')),
        120000,
      );
      await expectLater(
        s.confirmStockIntake(
          requestId: draft.requestId,
          establishment: s.selectedEstablishmentId!,
          lines: inputs,
          method: 'mpesa',
        ),
        throwsA(isA<AppError>()),
      );
      final snapshot = await s.exportSnapshot();
      await s.restoreSnapshot(snapshot, replace: true);
      await signInAdmin(s);
      s.dispose();
      await db.close();
      db = AppDatabase(NativeDatabase(file));
      s = FoundationService(db, deviceId: 'bulk', passwords: FastPasswords());
      await s.initialize();
      await signInAdmin(s);
      expect(
        (await s.stock()).fold<int>(0, (q, p) => q + amount(p, 'quantity')),
        120000,
      );
      expect((await s.records('purchase')).length, 5);
      await s.confirmStockIntake(
        requestId: draft.requestId,
        establishment: s.selectedEstablishmentId!,
        lines: inputs,
      );
      expect((await s.records('purchase')).length, 5);
    } finally {
      s.dispose();
      await db.close();
      await dir.delete(recursive: true);
    }
  });

  test('new product, aliases and all purchases roll back together; bag conversion computes 42 and 52.50 MT', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final s = FoundationService(
      db,
      deviceId: 'atomic-bulk',
      passwords: FastPasswords(),
    );
    addTearDown(() async {
      s.dispose();
      await db.close();
    });
    await s.initialize();
    await s.setup(setup);
    await signInAdmin(s);
    final bag = await s.saveUnit(
      name: 'Saco 25 kg',
      symbol: 'sc25',
      base: 'kg',
      factor: '25',
    );
    final inactive = await s.saveProduct(
      const ProductInput(
        name: 'Inactivo',
        costMinor: 1,
        priceMinor: 2,
        active: false,
      ),
    );
    final rice = StockIntakeLine(
      newProduct: const ProductInput(
        name: 'Arroz',
        barcode: 'RICE',
        barcodes: ['RICE-ALT'],
        unit: 'kg',
        costMinor: 4200,
        priceMinor: 5250,
      ),
      quantity: 1000,
      unit: bag,
      goods: 100000,
      extra: 5000,
      barcodes: ['RICE-ALT'],
    );
    await expectLater(
      s.confirmStockIntake(
        requestId: 'rollback',
        establishment: s.selectedEstablishmentId!,
        lines: [
          rice,
          StockIntakeLine(
            productId: inactive,
            quantity: 1000,
            unit: 'unit',
            goods: 1,
            salePrice: 3,
            expectedRevision: 1,
          ),
        ],
      ),
      throwsA(isA<AppError>()),
    );
    expect(await s.findBarcode('RICE'), isNull);
    expect(await s.records('purchase'), isEmpty);
    await s.confirmStockIntake(
      requestId: 'rice',
      establishment: s.selectedEstablishmentId!,
      lines: [rice],
    );
    final product = (await s.findBarcode('RICE-ALT'))!;
    expect(product.product.costMinor, 4200);
    expect(product.product.priceMinor, 5250);
    expect(
      (await s.stock()).firstWhere(
        (r) => r['id'] == product.product.id,
      )['quantity'],
      25000,
    );
    expect((await s.records('purchase')).single.number('total'), 105000);
    await s.confirmStockIntake(
      requestId: 'alias',
      establishment: s.selectedEstablishmentId!,
      lines: [
        StockIntakeLine(
          productId: product.product.id,
          quantity: 500,
          unit: 'kg',
          goods: 2100,
          barcodes: ['ANOTHER-SERIAL'],
          salePrice: 5500,
          expectedRevision: product.product.revision,
        ),
      ],
    );
    expect(
      (await s.findBarcode('ANOTHER-SERIAL'))!.product.id,
      product.product.id,
    );
    expect((await s.findBarcode('RICE'))!.product.priceMinor, 5500);
    await expectLater(
      s.saveProduct(
        const ProductInput(
          name: 'Duplicado',
          barcode: 'ANOTHER-SERIAL',
          costMinor: 1,
          priceMinor: 2,
        ),
      ),
      throwsA(isA<AppError>()),
    );
    final snapshot = await s.exportSnapshot();
    await s.restoreSnapshot(snapshot, replace: true);
    await signInAdmin(s);
    expect(
      (await s.findBarcode('ANOTHER-SERIAL'))!.product.id,
      product.product.id,
    );
    final bad = jsonDecode(jsonEncode(snapshot)) as Map<String, dynamic>;
    final records = bad['tables']['business_records'] as List;
    final meta = records.firstWhere((r) => r['id'] == 'meta:$inactive');
    final data = jsonDecode(meta['data'] as String) as Map<String, dynamic>;
    data['barcodes'] = ['ANOTHER-SERIAL'];
    meta['data'] = jsonEncode(data);
    await expectLater(
      s.restoreSnapshot(bad, replace: true),
      throwsA(isA<AppError>()),
    );
    expect(
      (await s.stock()).firstWhere(
        (r) => r['id'] == product.product.id,
      )['quantity'],
      25500,
    );
  });

  test('inventory permission does not grant product creation or barcode association; store scope is checked', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final s = FoundationService(
      db,
      deviceId: 'bulk-role',
      passwords: FastPasswords(),
    );
    addTearDown(() async {
      s.dispose();
      await db.close();
    });
    await s.initialize();
    await s.setup(setup);
    await signInAdmin(s);
    final product = await s.saveProduct(
      const ProductInput(
        name: 'Chip',
        barcode: 'KNOWN',
        costMinor: 1,
        priceMinor: 2,
      ),
    );
    final store = s.selectedEstablishmentId!;
    await s.saveUser(
      name: 'Stock',
      username: 'stock',
      role: 'SELLER',
      grants: {Capability.inventory},
    );
    final user = s.loginUsers.firstWhere((u) => u.username == 'stock');
    await s.logout();
    await s.login(user.id, '');
    await s.confirmStockIntake(
      requestId: 'allowed',
      establishment: store,
      lines: [
        StockIntakeLine(
          productId: product,
          quantity: 1000,
          unit: 'unit',
          goods: 1,
          barcodes: ['KNOWN'],
        ),
      ],
    );
    await expectLater(
      s.confirmStockIntake(
        requestId: 'denied',
        establishment: store,
        lines: [
          StockIntakeLine(
            productId: product,
            quantity: 1000,
            unit: 'unit',
            goods: 1,
            barcodes: ['UNKNOWN'],
          ),
        ],
      ),
      throwsA(isA<AppError>()),
    );
    await expectLater(
      s.confirmStockIntake(
        requestId: 'new',
        establishment: store,
        lines: [
          const StockIntakeLine(
            newProduct: ProductInput(name: 'New', costMinor: 1, priceMinor: 2),
            quantity: 1000,
            unit: 'unit',
            goods: 1,
          ),
        ],
      ),
      throwsA(isA<AppError>()),
    );
    await expectLater(
      s.confirmStockIntake(
        requestId: 'scope',
        establishment: 'other-store',
        lines: [
          StockIntakeLine(
            productId: product,
            quantity: 1000,
            unit: 'unit',
            goods: 1,
          ),
        ],
      ),
      throwsA(isA<AppError>()),
    );
    expect((await s.stock()).single['quantity'], 1000);
  });
}
