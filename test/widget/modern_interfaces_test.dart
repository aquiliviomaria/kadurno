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
import 'package:kadurno/features/products/inline_scanner.dart';

import '../support.dart';
import 'pump_data.dart';

void main() {
  testWidgets(
    'ten interfaces render at phone and tablet sizes with persistent records',
    (tester) async {
      await tester.runAsync(() async {
        final db = AppDatabase(NativeDatabase.memory());
        final s = FoundationService(
          db,
          deviceId: 'interface-preview',
          passwords: FastPasswords(),
        );
        await s.initialize();
        await s.setup(
          const SetupInput(
            business: 'Mercearia da família',
            establishment: 'Loja principal',
            name: 'Maria',
            username: 'maria',
            poultry: true,
          ),
        );
        await s.login(s.loginUsers.single.id, '');
        await s.saveProduct(
          const ProductInput(
            name: 'Arroz',
            unit: 'kg',
            costMinor: 4000,
            priceMinor: 8000,
            initialQuantity: 25000,
            minimum: 2000,
          ),
        );
        await s.saveProduct(
          const ProductInput(
            name: 'Óleo',
            unit: 'l',
            costMinor: 12000,
            priceMinor: 18000,
            initialQuantity: 10000,
          ),
        );
        final contact = await s.saveContact(
          name: 'Maria Silva',
          phone: '841234567',
        );
        final poultryContact = await s.saveContact(
          name: 'João Manuel',
          phone: '851234567',
          type: 'both',
        );
        await s.registerDebt(
          contact: contact,
          description: 'Compra a crédito',
          total: 250000,
          paid: 50000,
          origin: 'shop',
          direction: 'receive',
          date: '2026-12-15',
          due: '2026-12-20',
          notes: '',
        );
        await s.registerDebt(
          contact: poultryContact,
          description: 'Frangos a crédito',
          total: 30000,
          paid: 0,
          origin: 'poultry',
          direction: 'receive',
          date: '2026-12-16',
          due: '',
          notes: '',
        );
        await s.createFlock(name: 'Lote A', birds: 150, cost: 1200000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final sdk = Platform.environment['FLUTTER_ROOT'];
        if (sdk != null) {
          for (final font in {
            'Roboto': 'Roboto-Regular.ttf',
            'MaterialIcons': 'MaterialIcons-Regular.otf',
          }.entries) {
            final f = File(
              '$sdk/bin/cache/artifacts/material_fonts/${font.value}',
            );
            if (f.existsSync()) {
              await (FontLoader(font.key)..addFont(
                    Future.value(ByteData.sublistView(f.readAsBytesSync())),
                  ))
                  .load();
            }
          }
        }
        final boundary = GlobalKey();
        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [foundationProvider.overrideWithValue(s)],
            child: RepaintBoundary(key: boundary, child: const KadurnoApp()),
          ),
        );
        Future<void> settle() => settleData(tester, realAsync: true);
        await settle();
        final imageContext = tester.element(find.byType(Scaffold).first);
        for (final name in ['shop', 'chicken', 'debt', 'calculator']) {
          await precacheImage(
            ResizeImage(
              AssetImage('assets/illustrations/$name-icon.png'),
              width: 320,
            ),
            imageContext,
          );
        }
        for (final name in ['shop', 'poultry']) {
          await precacheImage(
            ResizeImage(
              AssetImage('assets/illustrations/$name-hero.png'),
              width: 1000,
            ),
            imageContext,
          );
        }
        for (final name in ['rice', 'oil']) {
          await precacheImage(
            ResizeImage(
              AssetImage('assets/illustrations/$name-icon.png'),
              width: 200,
            ),
            imageContext,
          );
        }
        await precacheImage(
          const AssetImage('assets/illustrations/basket-mark.png'),
          imageContext,
        );
        await settle();
        final router = GoRouter.of(imageContext);
        Future<void> shot(String name) async {
          final image =
              await (boundary.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File('build/previews/modern-$name.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        }

        for (final size in [
          const Size(390, 844),
          const Size(800, 1100),
          const Size(320, 640),
        ]) {
          tester.view.physicalSize = size;
          final suffix = size.width.toInt();
          for (final page in {
            'home': '/home',
            'shop': '/shop',
            'poultry': '/poultry',
            'debts': '/operations/debts',
            'contacts': '/operations/contacts',
            'pricing': '/pricing',
            'sales': '/sales',
            'products': '/products',
          }.entries) {
            router.go(page.value);
            await settle();
            expect(
              tester.takeException(),
              isNull,
              reason: '${page.key} at $size',
            );
            if (page.key == 'sales') {
              expect(find.byType(InlineScanner), findsOneWidget);
              expect(find.text('Total: 0,00 MT'), findsOneWidget);
              expect(
                find.text('Finalizar venda').hitTestable(),
                findsOneWidget,
              );
            }
            await shot('${page.key}-$suffix');
            if (page.key == 'products') {
              await tester.tap(find.text('Novo produto'));
              await settle();
              expect(tester.takeException(), isNull);
              await shot('product-editor-$suffix');
              await tester.binding.handlePopRoute();
              await settle();
            }
          }
        }
        // Exercise populated layouts as well as empty states.
        tester.view.physicalSize = const Size(390, 844);
        router.go('/sales');
        await settle();
        for (final product in ['Arroz', 'Óleo']) {
          if (product == 'Óleo') {
            final search = find.byWidgetPredicate(
              (w) =>
                  w is TextField &&
                  w.decoration?.labelText == 'Pesquisar produto…',
            );
            await tester.enterText(search, product);
            await settle();
          }
          await tester.ensureVisible(
            find.widgetWithText(ListTile, product).first,
          );
          await settle();
          await tester.tap(find.widgetWithText(ListTile, product).first);
          await settle();
          await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
          await settle();
        }
        expect(find.text('Total: 260,00 MT'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await shot('sales-selected-390');
        tester.view.physicalSize = const Size(320, 640);
        await settle();
        expect(tester.takeException(), isNull);
        await shot('sales-selected-320');
        tester.platformDispatcher.textScaleFactorTestValue = 1.8;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        router.go('/sales');
        await settle();
        expect(tester.takeException(), isNull, reason: 'POS with large text');
        tester.platformDispatcher.clearTextScaleFactorTestValue();
        tester.view.physicalSize = const Size(390, 844);
        router.go('/pricing');
        await settle();
        final materials = find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == 'Materiais (MT)',
        );
        await tester.ensureVisible(materials);
        await tester.enterText(materials, '500');
        await tester.ensureVisible(
          find.widgetWithText(FilledButton, 'Calcular'),
        );
        await settle();
        await tester.tap(find.widgetWithText(FilledButton, 'Calcular'));
        await settle();
        await tester.ensureVisible(find.text('Quanto quer ganhar?'));
        await settle();
        await shot('pricing-result-390');
        expect(tester.takeException(), isNull);
        for (final module in ['shop', 'poultry']) {
          router.go('/$module');
          await settle();
          await tester.scrollUntilVisible(
            find.text('Estatísticas e tendências'),
            250,
            scrollable: find.byType(Scrollable).first,
          );
          await settle();
          await shot('$module-trends-390');
          expect(tester.takeException(), isNull);
        }
        router.go('/poultry');
        await settle();
        await tester.scrollUntilVisible(
          find.text('Novo lote'),
          -250,
          scrollable: find.byType(Scrollable).first,
        );
        await settle();
        for (
          var i = 0;
          i < 10 && find.text('Novo lote').hitTestable().evaluate().isEmpty;
          i++
        ) {
          await tester.drag(find.byType(ListView).first, const Offset(0, 250));
          await settle();
        }
        await tester.tap(find.text('Novo lote').hitTestable());
        for (
          var i = 0;
          i < 200 && find.text('Novo lote de frangos').evaluate().isEmpty;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await settle();
        }
        expect(find.text('Novo lote de frangos'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await settle();
        router.go('/shop/debts');
        await settle();
        expect(find.text('Maria Silva'), findsOneWidget);
        expect(find.text('João Manuel'), findsNothing);
        expect(find.text('2000,00 MT'), findsWidgets);
        router.go('/poultry/debts');
        await settle();
        expect(find.text('João Manuel'), findsOneWidget);
        expect(find.text('Maria Silva'), findsNothing);
        expect(find.text('300,00 MT'), findsWidgets);
        router.go('/shop');
        await settle();
        expect(find.byType(BackButton), findsNothing);
        expect(find.byTooltip('Menu'), findsOneWidget);
        router.push('/sales');
        await settle();
        expect(find.byType(BackButton), findsOneWidget);
        expect(find.byTooltip('Menu'), findsNothing);
        router.go('/shop');
        await settle();
        await tester.tap(find.byTooltip('Menu'));
        await settle();
        await shot('menu-390');
        await tester.binding.handlePopRoute();
        await settle();
        s.lock();
        await settle();
        await shot('login-390');
        expect(
          find.text('Acesso local. Sem necessidade de Internet.'),
          findsNothing,
        );
        expect(find.text('Maria').hitTestable(), findsNothing);
        await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
        await settle();
        await tester.tap(find.byType(DropdownButtonFormField<String>));
        await settle();
        expect(find.text('Maria').hitTestable(), findsOneWidget);
        await tester.binding.handlePopRoute();
        await settle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        s.dispose();
        await db.close();
      });
    },
  );
}
