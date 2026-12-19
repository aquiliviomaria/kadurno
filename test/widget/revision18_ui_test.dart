import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kadurno/app/app.dart';
import 'package:kadurno/app/providers.dart';
import 'package:kadurno/core/database/database.dart';
import 'package:kadurno/features/foundation/foundation_service.dart';
import 'package:kadurno/features/foundation/editors.dart';

import '../support.dart';
import 'pump_data.dart';

void main() {
  testWidgets(
    'compact login, modal cart and partial payment without telephone',
    (tester) async {
      await tester.runAsync(() async {
        final db = AppDatabase(NativeDatabase.memory());
        final s = FoundationService(
          db,
          deviceId: 'ui18',
          passwords: FastPasswords(),
        );
        await s.initialize();
        await s.setup(setup);
        final capture = GlobalKey();
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 568);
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
        await tester.pumpWidget(
          ProviderScope(
            overrides: [foundationProvider.overrideWithValue(s)],
            child: RepaintBoundary(key: capture, child: const KadurnoApp()),
          ),
        );
        Future<void> settle() => settleData(tester, realAsync: true);
        Future<void> tap(Finder f) async {
          await tester.ensureVisible(f);
          await settle();
          await tester.tap(f);
          await settle();
        }

        Future<void> shot(String name) async {
          await settle();
          expect(tester.takeException(), isNull);
          final image =
              await (capture.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File('build/previews/revision18-$name.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        }

        await settle();
        final imageContext = tester.element(find.byType(Scaffold).first);
        await precacheImage(
          const AssetImage('assets/illustrations/basket-mark.png'),
          imageContext,
        );
        await precacheImage(
          const ResizeImage(
            AssetImage('assets/illustrations/bread-icon.png'),
            width: 200,
          ),
          imageContext,
        );
        await settle();
        expect(find.byType(DropdownButtonFormField<String>), findsNothing);
        expect(find.text(setup.name), findsNothing);
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is Image &&
                w.image is AssetImage &&
                (w.image as AssetImage).assetName.contains('shop-hero'),
          ),
          findsNothing,
        );
        expect(
          tester
              .getTopLeft(find.text('Gestão simples.\nNegócios organizados.'))
              .dy,
          greaterThan(
            tester
                .getBottomLeft(find.widgetWithText(FilledButton, 'Entrar'))
                .dy,
          ),
        );
        final scroll = tester.state<ScrollableState>(
          find.byType(Scrollable).first,
        );
        expect(scroll.position.maxScrollExtent, 0);
        await shot('login-320');
        await tap(find.widgetWithText(FilledButton, 'Entrar'));
        expect(find.text(setup.name), findsNothing);
        await tap(find.byType(DropdownButtonFormField<String>));
        expect(find.text(setup.name).hitTestable(), findsOneWidget);
        await tap(find.text(setup.name).last);
        expect(tester.takeException(), isNull);
        await signInAdmin(s);
        await settle();
        await s.saveProduct(
          const ProductInput(
            name: 'Pão',
            unit: 'unit',
            costMinor: 500,
            priceMinor: 1000,
            initialQuantity: 10000,
          ),
        );
        final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
        router.go('/sales');
        await settle();
        await tap(find.text('Pão').first);
        await tap(find.widgetWithText(FilledButton, 'Guardar'));
        await tap(find.byTooltip('Reduzir tamanho dos itens'));
        await tap(find.byTooltip('Ver produtos seleccionados'));
        expect(find.text('Carrinho'), findsOneWidget);
        await shot('cart-320');
        await tap(find.text('Continuar para pagamento'));
        for (
          var i = 0;
          i < 100 && find.text('Receber pagamento').evaluate().isEmpty;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await settle();
        }
        await tap(find.text('Pagar agora').last);
        await tap(find.text('Pagar uma parte').last);
        final paid = find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              w.decoration?.labelText == 'Valor entregue pelo cliente',
        );
        await tester.ensureVisible(paid);
        await tester.enterText(paid, '5');
        await settle();
        await tap(find.text('Novo cliente'));
        final name = find.widgetWithText(TextFormField, 'Nome do cliente');
        await tester.ensureVisible(name);
        await tester.enterText(name, 'Cliente sem telefone');
        await settle();
        await shot('partial-payment-320');
        await tap(find.widgetWithText(FilledButton, 'Guardar'));
        for (
          var i = 0;
          i < 200 && find.byType(EditorFrame).evaluate().isNotEmpty;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await settle();
        }
        final sale = (await s.records('sale')).single;
        expect(sale.number('paid'), 500);
        final debt = (await s.generalDebts()).single;
        expect(debt.number('total') - debt.number('paid'), 500);
        final customer = (await s.records('contact')).single;
        expect(customer.text('phone'), '');
        await tap(find.text('Nova venda').last);
        router.go('/operations/contacts');
        await settle();
        expect(find.text('Pagamento pendente'), findsWidgets);
        await shot('contacts-320');
        router.go('/sync');
        await settle();
        expect(find.text('Ler QR do administrador'), findsOneWidget);
        await shot('sync-320');
        await tester.pumpWidget(const SizedBox.shrink());
        s.dispose();
        await db.close();
      });
    },
  );
}
