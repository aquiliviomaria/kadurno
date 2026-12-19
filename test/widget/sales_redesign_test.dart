import 'dart:async';

import 'package:kadurno/features/products/inline_scanner.dart';

import 'pump_data.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/app/app.dart';
import 'package:kadurno/app/providers.dart';
import 'package:kadurno/core/database/database.dart';
import 'package:kadurno/features/foundation/foundation_service.dart';
import 'package:kadurno/features/products/product_thumbnail.dart';

import '../support.dart';

void main() {
  testWidgets(
    'phone POS shows grocery icons, preserves cart and saves a payment',
    (tester) async {
      await tester.runAsync(() async {
        final db = AppDatabase(NativeDatabase.memory());
        final s = FoundationService(
          db,
          deviceId: 'pos-widget',
          passwords: FastPasswords(),
        );
        await s.initialize();
        await s.setup(setup);
        await signInAdmin(s);
        final fish = await s.saveProduct(
          const ProductInput(
            name: 'Peixe fresco',
            barcode: '1234567890123',
            unit: 'kg',
            costMinor: 10000,
            priceMinor: 17500,
          ),
        );
        await s.purchase(
          productId: fish,
          quantity: 5000,
          total: 50000,
          paid: 50000,
        );
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final sdk = Platform.environment['FLUTTER_ROOT'];
        if (sdk != null) {
          for (final font in {
            'Roboto': 'Roboto-Regular.ttf',
            'MaterialIcons': 'MaterialIcons-Regular.otf',
          }.entries) {
            final file = File(
              '$sdk/bin/cache/artifacts/material_fonts/${font.value}',
            );
            if (file.existsSync()) {
              await (FontLoader(font.key)..addFont(
                    Future.value(ByteData.sublistView(file.readAsBytesSync())),
                  ))
                  .load();
            }
          }
        }
        final capture = GlobalKey();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [foundationProvider.overrideWithValue(s)],
            child: RepaintBoundary(key: capture, child: const KadurnoApp()),
          ),
        );
        await settleData(tester, realAsync: true);
        await tester.tap(find.text('Loja').first);
        await settleData(tester, realAsync: true);
        await tester.tap(find.text('Nova venda'));
        await settleData(tester, realAsync: true);
        expect(find.byType(ProductThumbnail), findsOneWidget);
        expect(find.byTooltip('Introduzir código'), findsNothing);
        unawaited(
          (tester.state(find.byType(InlineScanner)) as dynamic).accept(
            '1234567890123',
          ) as Future<void>,
        );
        await settleData(tester, realAsync: true);
        final qty = find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == 'Quantidade',
        );
        await tester.enterText(qty, '1,5');
        await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
        await settleData(tester, realAsync: true);
        expect(find.byIcon(Icons.shopping_cart_outlined), findsOneWidget);
        expect(find.text('Total: 262,50 MT'), findsOneWidget);
        expect(find.byType(BackButton), findsOneWidget);
        expect(find.byTooltip('Menu'), findsNothing);
        await tester.dragFrom(const Offset(0, 250), const Offset(300, 0));
        await settleData(tester, realAsync: true);
        expect(find.text('Alimentação'), findsNothing);
        await tester.tap(find.text('Início'));
        await settleData(tester, realAsync: true);
        await tester.tap(find.text('Precificar'));
        await settleData(tester, realAsync: true);
        await tester.binding.handlePopRoute();
        await settleData(tester, realAsync: true);
        await tester.binding.handlePopRoute();
        await settleData(tester, realAsync: true);
        expect(find.text('Total: 262,50 MT'), findsOneWidget);
        final boundary =
            capture.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final file = File('build/previews/sales-phone.png');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
        await tester.tap(find.text('Finalizar venda'));
        await settleData(tester, realAsync: true);
        final amount = find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              w.decoration?.labelText == 'Valor entregue pelo cliente',
        );
        await tester.enterText(amount, '300');
        await settleData(tester, realAsync: true);
        expect(find.text('Troco: 37,50 MT'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
        await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
        await settleData(tester, realAsync: true);
        for (
          var i = 0;
          i < 100 && find.text('Venda guardada').evaluate().isEmpty;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await settleData(tester, realAsync: true);
        }
        expect(
          find.text('Venda guardada'),
          findsOneWidget,
          reason: tester
              .widgetList<Text>(find.byType(Text))
              .map((t) => t.data)
              .join(' | '),
        );
        expect((await s.records('sale')).single.number('paid'), 26250);
        expect((await s.stock()).single['quantity'], 3500);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        s.dispose();
        await db.close();
      });
    },
  );
}
