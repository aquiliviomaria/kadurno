import 'pump_data.dart';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/app/providers.dart';
import 'package:kadurno/app/theme.dart';
import 'package:kadurno/core/database/database.dart';
import 'package:kadurno/features/foundation/foundation_service.dart';
import 'package:kadurno/features/operations/sales_screen.dart';
import 'package:kadurno/features/operations/debts_screen.dart';

import '../support.dart';

void main() {
  late AppDatabase db;
  late FoundationService service;
  setUp(() async {
    // Create the database and serial queue outside the widget fake-async zone.
    db = AppDatabase(NativeDatabase.memory());
    service = FoundationService(
      db,
      deviceId: 'sale-widget',
      passwords: FastPasswords(),
    );
    await service.initialize();
    await service.setup(setup);
    await signInAdmin(service);
    final id = await service.saveProduct(
      const ProductInput(
        name: 'Arroz',
        unit: 'kg',
        costMinor: 10000,
        priceMinor: 15000,
      ),
    );
    await service.purchase(
      productId: id,
      quantity: 25000,
      total: 250000,
      paid: 250000,
    );
  });
  tearDown(() async {
    service.dispose();
    await db.close();
  });
  testWidgets('phone debts show unpaid red, paid green and filter correctly', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final contact = await service.saveContact(name: 'Maria');
      await service.financeEntry(
        kind: 'loan',
        value: 10000,
        description: 'Empréstimo',
        contact: contact,
      );
      final debt = (await service.records('debt')).single;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [foundationProvider.overrideWithValue(service)],
          child: const MaterialApp(home: DebtsScreen()),
        ),
      );
      await settleData(tester, realAsync: true);
      expect(
        tester.widget<Text>(find.text('Pendente')).style?.color,
        KadurnoTheme.debt,
      );
      await service.payDebt(debt.id, 10000);
      await tester.tap(find.byTooltip('Actualizar'));
      await settleData(tester, realAsync: true);
      expect(
        tester.widget<Text>(find.text('Pago')).style?.color,
        KadurnoTheme.success,
      );
      await tester.tap(find.byTooltip('Pesquisar e filtrar'));
      await settleData(tester, realAsync: true);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Por pagar'));
      await settleData(tester, realAsync: true);
      expect(find.text('Pago'), findsNothing);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Pagas'));
      await settleData(tester, realAsync: true);
      expect(find.text('Pago'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
  testWidgets('phone sale form persists quantity, change and stock', (
    tester,
  ) async {
    await tester.runAsync(() async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [foundationProvider.overrideWithValue(service)],
          child: const MaterialApp(home: SalesScreen()),
        ),
      );
      await settleData(tester, realAsync: true);
      await tester.tap(find.text('Arroz'));
      await settleData(tester, realAsync: true);
      Future<void> fill(String label, String value) async {
        final field = find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == label,
        );
        await tester.ensureVisible(field);
        await tester.enterText(field, value);
      }

      await fill('Quantidade', '0,5');
      await tester.tap(find.text('Guardar'));
      await settleData(tester, realAsync: true);
      await tester.tap(find.text('Finalizar venda'));
      await settleData(tester, realAsync: true);
      await fill('Valor entregue pelo cliente', '100');
      await tester.ensureVisible(find.text('Guardar'));
      await tester.tap(find.text('Guardar'));
      await settleData(tester, realAsync: true);
      for (
        var i = 0;
        i < 100 && find.text('Venda guardada').evaluate().isEmpty;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await settleData(tester, realAsync: true);
      }
      expect(find.text('Venda guardada'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final sale = (await service.records('sale')).single;
      expect(sale.number('total'), 7500);
      expect(sale.number('change'), 2500);
      expect((await service.stock()).single['quantity'], 24500);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
