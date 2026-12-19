import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/app/providers.dart';
import 'package:kadurno/app/theme.dart';
import 'package:kadurno/core/database/database.dart';
import 'package:kadurno/features/foundation/foundation_service.dart';
import 'package:kadurno/features/products/pricing_screen.dart';

import '../support.dart';
import 'pump_data.dart';

void main() {
  testWidgets(
    'recipe portions, manual price and saved ingredients survive backup restore',
    (tester) async {
      await tester.runAsync(() async {
        final db = AppDatabase(NativeDatabase.memory());
        final s = FoundationService(
          db,
          deviceId: 'food',
          passwords: FastPasswords(),
        );
        await s.initialize();
        await s.setup(setup);
        await signInAdmin(s);
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final sdk = Platform.environment['FLUTTER_ROOT'];
        if (sdk != null) {
          for (final entry in {
            'Roboto': 'Roboto-Regular.ttf',
            'MaterialIcons': 'MaterialIcons-Regular.otf',
          }.entries) {
            final file = File(
              '$sdk/bin/cache/artifacts/material_fonts/${entry.value}',
            );
            if (file.existsSync()) {
              await (FontLoader(entry.key)..addFont(
                    Future.value(ByteData.sublistView(file.readAsBytesSync())),
                  ))
                  .load();
            }
          }
        }
        final preview = GlobalKey();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [foundationProvider.overrideWithValue(s)],
            child: MaterialApp(
              theme: KadurnoTheme.create(Brightness.light),
              builder: (_, child) =>
                  RepaintBoundary(key: preview, child: child),
              home: const PricingScreen(initialMode: 'food'),
            ),
          ),
        );
        Future<void> settle() => settleData(tester, realAsync: true);
        Future<void> shot(String name) async {
          final boundary =
              preview.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await boundary.toImage();
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          await Directory('build/previews').create(recursive: true);
          await File('build/previews/$name.png')
              .writeAsBytes(data!.buffer.asUint8List());
          image.dispose();
        }

        Future<void> fill(String label, String value) async {
          final f = find.byWidgetPredicate(
            (w) => w is TextField && w.decoration?.labelText == label,
          );
          await tester.ensureVisible(f);
          await tester.enterText(f, value);
          await settle();
        }

        Future<void> tap(String label) async {
          for (var i = 0; i < 12 && find.text(label).evaluate().isEmpty; i++) {
            await tester.drag(
              find.byType(ListView).first,
              const Offset(0, 500),
            );
            await settle();
          }
          await tester.ensureVisible(find.text(label));
          await settle();
          for (
            var i = 0;
            i < 8 && find.text(label).hitTestable().evaluate().isEmpty;
            i++
          ) {
            await tester.drag(
              find.byType(ListView).first,
              const Offset(0, -300),
            );
            await settle();
          }
          expect(find.text(label).hitTestable(), findsOneWidget);
          await tester.tap(find.text(label));
          await settle();
        }

        await settle();
        await fill('Nome do serviço ou receita', 'Bolos');
        await shot('pricing-food-form-390');
        expect(find.byType(ChoiceChip), findsNothing);
        expect(find.text('Cálculo simples de produtos'), findsNothing);
        await tap('Adicionar ingrediente');
        expect(
          tester.widget<Dialog>(find.byType(Dialog)).insetPadding!.horizontal,
          24,
        );
        expect(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.byType(Scaffold),
          ),
          findsNothing,
        );
        tester.view.physicalSize = const Size(320, 568);
        await settle();
        expect(tester.takeException(), isNull);
        await shot('pricing-ingredient-popup-320');
        tester.view.viewInsets = const FakeViewPadding(bottom: 180);
        addTearDown(tester.view.resetViewInsets);
        await settle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'Ingredient popup with keyboard',
        );
        tester.view.resetViewInsets();
        tester.view.physicalSize = const Size(390, 844);
        await settle();
        await fill('Nome', 'Farinha');
        await fill('Quantidade utilizada', '2');
        await fill('Quantidade comprada', '1');
        await fill('Custo de aquisição (MT)', '200');
        await tap('Guardar');
        expect(find.text('Farinha'), findsOneWidget);
        await fill('Quantas unidades ou porções produz?', '20');
        await tap('Mais opções');
        await fill('Impostos (%)', '10');
        await fill('Margem (%)', '30');
        await tap('Calcular');
        await settle();
        expect(find.text('33,33 MT'), findsOneWidget);
        expect(find.text('20,00 MT'), findsWidgets);
        await tap('Arredondamento e preço manual');
        await fill('Preço final manual (opcional)', '40');
        await tap('Calcular');
        await tap('Detalhes do cálculo');
        expect(find.text('Lucro estimado: 16,00 MT'), findsOneWidget);
        expect(find.text('Margem efectiva: 40,00%'), findsOneWidget);
        await tap('Guardar cálculo');
        for (
          var i = 0;
          i < 100 && (await s.records('pricing_calculation')).isEmpty;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await settle();
        }
        for (
          var i = 0;
          i < 100 && find.text('Cálculo guardado.').evaluate().isEmpty;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await settle();
        }
        expect(find.text('Cálculo guardado.'), findsOneWidget);
        final saved = (await s.records('pricing_calculation')).single;
        expect((saved.data['ingredients'] as List).single['cost'], 40000);
        expect((saved.data['fields'] as Map)['manual'], '40');
        expect(
          await s.listProducts(),
          isEmpty,
          reason: 'Recipe ingredients are independent from shop products',
        );
        await tap('Histórico');
        expect(find.text('Bolos'), findsOneWidget);
        await tap('Serviços');
        expect(find.text('Bolos'), findsNothing);
        await tap('Novo');
        await fill('Nome do serviço ou receita', 'Entrega');
        await fill('Materiais (MT)', '50');
        await tap('Alimentos e bebidas');
        final recipeName = find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              w.decoration?.labelText == 'Nome do serviço ou receita',
        );
        expect(tester.widget<TextField>(recipeName).controller!.text, 'Bolos');
        await tap('Histórico');
        await tap('Bolos');
        expect(find.text('Farinha'), findsOneWidget);
        await shot('pricing-history-details-390');
        await tap('Editar');
        expect(tester.widget<TextField>(recipeName).controller!.text, 'Bolos');
        await fill('Nome do serviço ou receita', 'Bolos novos');
        await tap('Calcular');
        await tap('Guardar alterações');
        await settle();
        final edited = (await s.records('pricing_calculation')).single;
        expect(edited.id, saved.id);
        expect(edited.text('name'), 'Bolos novos');
        final snapshot = await s.exportSnapshot();
        await tap('Histórico');
        await tester.tap(find.byTooltip('Opções de Bolos novos'));
        await settle();
        await tap('Apagar');
        await fill('Motivo', 'Teste de eliminação');
        await tap('Apagar');
        for (
          var i = 0;
          i < 100 && (await s.records('pricing_calculation')).isNotEmpty;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await settle();
        }
        expect(await s.records('pricing_calculation'), isEmpty);
        await tester.pumpWidget(const SizedBox.shrink());
        await s.restoreSnapshot(snapshot, replace: true);
        await signInAdmin(s);
        expect(
          (await s.records('pricing_calculation')).single.text('name'),
          'Bolos novos',
        );
        expect(tester.takeException(), isNull);
        s.dispose();
        await db.close();
      });
    },
  );
}
