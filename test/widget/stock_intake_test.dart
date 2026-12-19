import 'dart:async';

import 'package:kadurno/features/products/inline_scanner.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/app/app.dart';
import 'package:kadurno/app/theme.dart';
import 'package:kadurno/features/operations/stock_intake_editor.dart';
import 'package:kadurno/features/operations/stock_intake_draft.dart';
import 'package:kadurno/app/providers.dart';
import 'package:kadurno/core/database/database.dart';
import 'package:kadurno/features/foundation/foundation_service.dart';

import '../support.dart';
import 'pump_data.dart';

void main() {
  testWidgets(
    'stock scanner groups known and staged products, aliases a serial and commits only at the end',
    (tester) async {
      await tester.runAsync(() async {
        final db = AppDatabase(NativeDatabase.memory());
        final s = FoundationService(
          db,
          deviceId: 'scan-ui',
          passwords: FastPasswords(),
        );
        await s.initialize();
        await s.setup(setup);
        await signInAdmin(s);
        final known = await s.saveProduct(
          const ProductInput(
            name: 'Vodacom 10 MT',
            barcode: '001',
            costMinor: 500,
            priceMinor: 1000,
          ),
        );
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [foundationProvider.overrideWithValue(s)],
            child: const KadurnoApp(),
          ),
        );
        Future<void> settle() => settleData(tester, realAsync: true);
        Future<void> tap(String text) async {
          if (find.text(text).evaluate().isEmpty) {
            await tester.scrollUntilVisible(
              find.text(text),
              280,
              scrollable: find.byType(Scrollable).last,
            );
          }
          final f = find.text(text).last;
          await tester.ensureVisible(f);
          await settle();
          await tester.tap(f);
          await settle();
        }

        Future<void> fill(String label, String value) async {
          final f = find.byWidgetPredicate(
            (w) => w is TextField && w.decoration?.labelText == label,
          );
          await tester.ensureVisible(f);
          await settle();
          await tester.enterText(f, value);
          await settle();
        }

        Future<void> scan(String code) async {
          final dynamic scanner = tester.state(find.byType(InlineScanner));
          scanner.gate.rearm();
          unawaited(scanner.accept(code) as Future<void>);
          await settle();
        }

        await settle();
        await tap('Loja');
        await tap('Adicionar stock');
        await tap('Registo em massa');
        await tap('Ler códigos de barras');
        await scan('001');
        await scan('001');
        expect(find.textContaining('2 Unidade na lista'), findsOneWidget);
        expect((await s.stock()).single['quantity'], 0);
        await scan('002');
        await tap('Novo produto');
        await fill('Nome do produto', 'Movitel 10 MT');
        await fill('Preço total de compra (MT)', '5');
        await fill('Preço de venda manual (opcional)', '10');
        await tap('Guardar');
        await scan('002');
        expect(find.textContaining('Movitel 10 MT: 2'), findsOneWidget);
        expect(await s.findBarcode('002'), isNull);
        await scan('003');
        await tap('Movitel 10 MT');
        expect(find.textContaining('Movitel 10 MT: 3'), findsOneWidget);
        await tap('Rever produtos');
        expect(find.text('Vodacom 10 MT'), findsOneWidget);
        expect(find.text('Movitel 10 MT'), findsOneWidget);
        expect(find.text('2 produtos · 5 Unidade'), findsOneWidget);
        expect((await s.stock()).single['quantity'], 0);
        await tap('Confirmar entrada');
        for (
          var i = 0;
          i < 200 && (await s.records('stock_intake')).isEmpty;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await settle();
        }
        await settle();
        expect((await s.records('purchase')).length, 2);
        expect(
          (await s.stock()).firstWhere((r) => r['id'] == known)['quantity'],
          2000,
        );
        expect(
          (await s.findBarcode('002'))!.product.id,
          (await s.findBarcode('003'))!.product.id,
        );
        expect((await s.listProducts()).length, 2);
        for (var i = 0; i < 200 && find.text('Menu').evaluate().isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await settle();
        }
        await tester.tap(find.text('Menu'));
        await settle();
        await tester.tap(
          find.descendant(
            of: find.byType(Drawer),
            matching: find.text('Nova venda'),
          ),
        );
        await settle();
        Future<void> saleScan(String code) async {
          final dynamic scanner = tester.state(find.byType(InlineScanner));
          scanner.gate.rearm();
          unawaited(scanner.accept(code) as Future<void>);
          await settle();
        }

        await saleScan('001');
        await tap('Guardar');
        await saleScan('001');
        await tap('Guardar');
        expect(find.textContaining('Vodacom 10 MT: 2'), findsOneWidget);
        await saleScan('UNKNOWN');
        await tap('Tentar outro código');
        expect(find.text('Total: 20,00 MT'), findsOneWidget);
        expect(
          (await s.stock()).firstWhere((r) => r['id'] == known)['quantity'],
          2000,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await s.records('purchase');
        s.dispose();
        await db.close();
      });
    },
  );
  testWidgets(
    'new rice form recommends 52.50 MT and retains a manual price when edited again',
    (tester) async {
      await tester.runAsync(() async {
        final db = AppDatabase(NativeDatabase.memory());
        final s = FoundationService(
          db,
          deviceId: 'quote-ui',
          passwords: FastPasswords(),
        );
        await s.initialize();
        await s.setup(setup);
        await signInAdmin(s);
        var line = IntakeDraftLine(
          key: 'rice',
          name: 'Arroz',
          saleUnit: 'kg',
          purchaseUnit: 'kg',
          quantity: 25000,
          goods: 100000,
          extra: 5000,
          margin: 2000,
          barcodes: {'RICE'},
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [foundationProvider.overrideWithValue(s)],
            child: MaterialApp(
              theme: KadurnoTheme.create(Brightness.light),
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () async {
                      line =
                          await showDialog<IntakeDraftLine>(
                            context: context,
                            builder: (_) =>
                                StockIntakeEditor(service: s, line: line),
                          ) ??
                          line;
                    },
                    child: const Text('Editar'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Editar'));
        await settleData(tester, realAsync: true);
        final manual = find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              w.decoration?.labelText == 'Preço de venda manual (opcional)',
        );
        await tester.ensureVisible(manual);
        await tester.pumpAndSettle();
        expect(find.text('Custo por Quilograma: 42,00 MT'), findsOneWidget);
        expect(find.text('Preço recomendado: 52,50 MT'), findsOneWidget);
        await tester.enterText(manual, '60');
        await tester.tap(find.text('Guardar'));
        await tester.pumpAndSettle();
        expect(line.input(s).newProduct!.costMinor, 4200);
        expect(line.input(s).newProduct!.priceMinor, 6000);
        await tester.tap(find.text('Editar'));
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(manual).controller!.text, '60,00');
        await tester.pumpWidget(const SizedBox.shrink());
        s.dispose();
        await db.close();
      });
    },
  );
}
