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
import 'package:kadurno/features/foundation/editors.dart';

import '../support.dart';
import 'pump_data.dart';

void main() {
  testWidgets(
    'lot opens directly and records mortality, sale, feeding and medication',
    (tester) async {
      await tester.runAsync(() async {
        final db = AppDatabase(NativeDatabase.memory());
        final service = FoundationService(
          db,
          deviceId: 'lot-detail',
          passwords: FastPasswords(),
        );
        await service.initialize();
        await service.setup(
          const SetupInput(
            business: 'Quinta Kadurno',
            establishment: 'Quinta',
            name: 'Maria',
            username: 'maria',
            poultry: true,
          ),
        );
        await service.login(service.loginUsers.single.id, '');
        final flock = await service.createFlock(
          name: 'Lote A',
          birds: 100,
          cost: 10000,
        );
        final feed = await service.saveReusable('resource', {
          'name': 'Ração inicial',
          'type': 'feed',
          'unit': 'kg',
        });
        final medicine = await service.saveReusable('resource', {
          'name': 'Medicamento A',
          'type': 'treatment',
          'unit': 'ml',
        });
        await service.purchaseResource(
          resource: feed,
          quantity: 10000,
          unit: 'kg',
          total: 10000,
        );
        await service.purchaseResource(
          resource: medicine,
          quantity: 20000,
          unit: 'ml',
          total: 20000,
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
            overrides: [foundationProvider.overrideWithValue(service)],
            child: RepaintBoundary(key: capture, child: const KadurnoApp()),
          ),
        );
        Future<void> settle() => settleData(tester, realAsync: true);
        Future<void> waitFor(Finder finder) async {
          for (var i = 0; i < 300 && finder.evaluate().isEmpty; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
            await settle();
          }
          expect(finder, findsWidgets);
        }

        Future<void> tap(Finder finder) async {
          await waitFor(finder);
          await tester.ensureVisible(finder);
          await settle();
          await tester.tap(finder);
          await settle();
        }

        Future<void> fill(String title, String value) async {
          final f = find.widgetWithText(TextFormField, title);
          await waitFor(f);
          await tester.ensureVisible(f);
          await settle();
          await tester.enterText(f, value);
          await settle();
        }

        Future<void> save() async {
          final title = tester
              .widget<EditorFrame>(find.byType(EditorFrame))
              .title;
          await tap(find.widgetWithText(FilledButton, 'Guardar'));
          for (
            var i = 0;
            i < 300 && find.text(title).evaluate().isNotEmpty;
            i++
          ) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
            await settle();
          }
          expect(find.text(title), findsNothing);
          if (!title.startsWith('Contagem antes')) {
            for (var i = 0; i < 300; i++) {
              final actions = find.ancestor(
                of: find.text('Registar mortes'),
                matching: find.byType(InkWell),
              );
              if (actions.evaluate().isNotEmpty &&
                  tester.widget<InkWell>(actions.first).onTap != null) {
                break;
              }
              await Future<void>.delayed(const Duration(milliseconds: 10));
              await settle();
            }
          }
        }

        await settle();
        await tap(find.text('Frangos'));
        await tap(find.text('Lote A'));
        expect(find.text('Registar mortes'), findsOneWidget);
        expect(find.text('Vender frangos'), findsOneWidget);
        await tap(find.text('Registar mortes'));
        await fill('Número de aves', '3');
        await save();
        expect((await service.records('flock')).single.number('alive'), 97);
        await tap(find.text('Vender frangos'));
        await waitFor(find.text('Contagem antes da venda · Lote A'));
        expect(find.text('Contagem antes da venda · Lote A'), findsOneWidget);
        await save();
        await waitFor(find.text('Vender frangos · Lote A'));
        expect(find.text('Vender frangos · Lote A'), findsOneWidget);
        await fill('Número de aves', '2');
        await fill('Valor total', '500');
        await tap(find.widgetWithText(FilledButton, 'Guardar'));
        await waitFor(find.text('Receber pagamento'));
        await save();
        for (final item in [
          ('Dar alimentação', 'Ração inicial · kg', '1'),
          ('Medicar / vacinar', 'Medicamento A · ml', '2'),
        ]) {
          await tap(find.text(item.$1));
          await waitFor(find.text('Seleccione'));
          await tap(find.text('Seleccione').last);
          await waitFor(find.text(item.$2));
          await tap(find.text(item.$2).last);
          await fill('Quantidade usada', item.$3);
          await save();
        }
        final updated = (await service.records('flock')).single;
        expect(updated.number('alive'), 95);
        expect(updated.number('dead'), 3);
        expect(updated.number('sold'), 2);
        expect(updated.number('revenue'), 50000);
        final stock = await service.records('resource_stock');
        expect(
          stock
              .singleWhere((r) => r.text('resource') == feed)
              .number('quantity'),
          9000,
        );
        expect(
          stock
              .singleWhere((r) => r.text('resource') == medicine)
              .number('quantity'),
          18000,
        );
        expect(
          (await service.records('flock_event'))
              .where((r) => r.text('flock') == flock)
              .map((r) => r.text('kind')),
          containsAll(['death', 'count', 'sale', 'feed', 'treatment']),
        );
        for (final width in [390, 320]) {
          tester.view.physicalSize = Size(width.toDouble(), 844);
          await tester.drag(find.byType(ListView).first, const Offset(0, 2000));
          await settle();
          expect(tester.takeException(), isNull);
          final image =
              await (capture.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File('build/previews/flock-detail-$width.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        }
        await tester.pumpWidget(const SizedBox.shrink());
        service.dispose();
        await db.close();
      });
    },
  );
}
