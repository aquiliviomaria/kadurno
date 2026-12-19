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

import '../support.dart';

void main() {
  testWidgets(
    'phone modules stay independent and service pricing saves and restores',
    (tester) async {
      await tester.runAsync(() async {
        final db = AppDatabase(NativeDatabase.memory());
        final s = FoundationService(
          db,
          deviceId: 'ui-redesign',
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
        final rice = await s.saveProduct(
          const ProductInput(
            name: 'Arroz',
            unit: 'kg',
            costMinor: 5000,
            priceMinor: 8000,
            minimum: 2000,
          ),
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
        final capture = GlobalKey();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [foundationProvider.overrideWithValue(s)],
            child: RepaintBoundary(key: capture, child: const KadurnoApp()),
          ),
        );
        await settleData(tester, realAsync: true);
        Future<void> shot(String name) async {
          final image =
              await (capture.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File('build/previews/$name.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        }

        Future<void> fill(String label, String text) async {
          final f = find.byWidgetPredicate(
            (w) => w is TextField && w.decoration?.labelText == label,
          );
          await tester.ensureVisible(f);
          await tester.enterText(f, text);
          await settleData(tester, realAsync: true);
        }

        await shot('modules-phone');
        await tester.tap(find.text('Loja'));
        await settleData(tester, realAsync: true);
        expect(find.text('Mortalidade'), findsNothing);
        expect(find.text('Vendas de frangos'), findsNothing);
        expect(find.text('Total recebido'), findsOneWidget);
        await shot('shop-phone');
        await tester.ensureVisible(find.text('Adicionar stock'));
        await settleData(tester, realAsync: true);
        await Scrollable.ensureVisible(
          tester.element(find.text('Adicionar stock')),
          alignment: .5,
        );
        await settleData(tester, realAsync: true);
        await tester.tap(find.text('Adicionar stock'));
        await settleData(tester, realAsync: true);
        await tester.tap(find.text('Compra / entrada'));
        await settleData(tester, realAsync: true);
        await fill('Quantidade adicionada', '1,5');
        await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
        await settleData(tester, realAsync: true);
        for (var i = 0; i < 50 && (await s.records('purchase')).isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await settleData(tester, realAsync: true);
        }
        expect(
          (await s.stock()).firstWhere((r) => r['id'] == rice)['quantity'],
          1500,
        );
        expect((await s.records('purchase')).single.number('paid'), 7500);
        for (
          var i = 0;
          i < 100 && find.byType(Dialog).evaluate().isNotEmpty;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await settleData(tester, realAsync: true);
        }
        expect(find.byType(Dialog), findsNothing);
        await tester.binding.handlePopRoute();
        await settleData(tester, realAsync: true);

        await tester.tap(find.byTooltip('Abrir menu do módulo'));
        await settleData(tester, realAsync: true);
        expect(
          find.descendant(of: find.byType(Drawer), matching: find.text('Loja')),
          findsOneWidget,
        );
        expect(find.text('Dívidas Gerais'), findsNothing);
        expect(find.text('Precificar'), findsNothing);
        expect(find.text('Sincronizar dispositivos'), findsNothing);
        expect(find.text('Alimentação'), findsNothing);

        await tester.tap(
          find.descendant(
            of: find.byType(Drawer),
            matching: find.text('Início'),
          ),
        );
        await settleData(tester, realAsync: true);
        await tester.tap(find.text('Frangos'));
        await settleData(tester, realAsync: true);
        expect(find.text('Adicionar stock'), findsNothing);
        expect(find.text('O que pretende registar hoje?'), findsOneWidget);
        await tester.tap(find.byTooltip('Abrir menu do módulo'));
        await settleData(tester, realAsync: true);
        expect(
          find.descendant(
            of: find.byType(Drawer),
            matching: find.text('Cuidados'),
          ),
          findsOneWidget,
        );
        expect(find.text('Precificar'), findsNothing);
        expect(find.text('Dívidas Gerais'), findsNothing);
        expect(find.text('Produtos'), findsNothing);
        await tester.binding.handlePopRoute();
        await settleData(tester, realAsync: true);
        expect(find.textContaining('Precisa de atenção'), findsNothing);
        await shot('poultry-phone');
        await tester.tap(find.text('Início'));
        await settleData(tester, realAsync: true);
        await tester.tap(find.text('Precificar'));
        await settleData(tester, realAsync: true);
        expect(find.text('Serviços'), findsOneWidget);
        expect(find.text('Alimentos e bebidas'), findsOneWidget);
        await shot('pricing-modes-phone');
        await tester.tap(find.text('Serviços'));
        await settleData(tester, realAsync: true);
        await fill('Nome do serviço ou receita', 'Corte de cabelo');
        await tester.ensureVisible(find.text('Cobrar pelo tempo (opcional)'));
        await settleData(tester, realAsync: true);
        await tester.tap(find.text('Cobrar pelo tempo (opcional)'));
        await settleData(tester, realAsync: true);
        await fill('Valor da hora (MT)', '100');
        await fill('Duração (horas)', '2');
        await fill('Materiais (MT)', '50');
        await tester.ensureVisible(find.text('Mais opções'));
        await settleData(tester, realAsync: true);
        await tester.tap(find.text('Mais opções'));
        await settleData(tester, realAsync: true);
        await fill('Impostos (%)', '10');
        await fill('Margem (%)', '40');
        await tester.ensureVisible(
          find.widgetWithText(FilledButton, 'Calcular'),
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Calcular'));
        await settleData(tester, realAsync: true);
        expect(find.text('500,00 MT'), findsOneWidget);
        expect(find.text('200,00 MT'), findsWidgets);
        await tester.ensureVisible(find.text('Guardar cálculo'));
        await settleData(tester, realAsync: true);
        for (
          var i = 0;
          i < 8 &&
              find.text('Guardar cálculo').hitTestable().evaluate().isEmpty;
          i++
        ) {
          await tester.drag(find.byType(ListView).first, const Offset(0, -300));
          await settleData(tester, realAsync: true);
        }
        await tester.tap(find.text('Guardar cálculo'));
        await settleData(tester, realAsync: true);
        for (
          var i = 0;
          i < 50 && (await s.records('pricing_calculation')).isEmpty;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await settleData(tester, realAsync: true);
        }
        expect(
          (await s.records('pricing_calculation')).single.text('name'),
          'Corte de cabelo',
        );
        for (
          var i = 0;
          i < 100 && find.text('Cálculo guardado.').evaluate().isEmpty;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await settleData(tester, realAsync: true);
        }
        expect(find.text('Cálculo guardado.'), findsOneWidget);
        final snapshot = await s.exportSnapshot();
        expect(snapshot['tables'], isNotNull);
        expect(s.signedIn, isTrue);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await s.records('pricing_calculation');
        s.dispose();
        await db.close();
      });
    },
  );
}
