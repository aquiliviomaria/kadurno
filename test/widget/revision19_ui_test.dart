import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/app/financial_charts.dart';
import 'package:kadurno/app/theme.dart';
import 'package:kadurno/features/foundation/foundation_service.dart';
import 'package:kadurno/features/modules/financial_overview.dart';
import 'package:kadurno/features/modules/flock_statistics.dart';

void main() {
  String money(int value) => '${(value / 100).toStringAsFixed(2)} MT';
  Future<void> fonts(WidgetTester tester) async {
    await tester.runAsync(() async {
      final sdk = Platform.environment['FLUTTER_ROOT'];
      if (sdk == null) return;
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
    });
  }

  final capture = GlobalKey();
  Future<void> show(
    WidgetTester tester,
    Widget child, {
    double scale = 1,
    bool reduced = false,
  }) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: KadurnoTheme.create(Brightness.light),
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(320, 740),
            textScaler: TextScaler.linear(scale),
            disableAnimations: reduced,
          ),
          child: RepaintBoundary(
            key: capture,
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  Future<void> snapshot(WidgetTester tester, String name) async {
    await tester.runAsync(() async {
      final image =
          await (capture.currentContext!.findRenderObject()
                  as RenderRepaintBoundary)
              .toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      Directory('build/previews').createSync(recursive: true);
      File('build/previews/$name.png')
          .writeAsBytesSync(data!.buffer.asUint8List());
      image.dispose();
    });
  }

  testWidgets(
    'empty report remains graphical and switching monthly result works at 320px',
    (tester) async {
      await fonts(tester);
      await show(
        tester,
        FinancialReportView(
          report: const {},
          format: money,
          end: DateTime(2027, 1, 1),
        ),
      );
      expect(find.byType(MoneyChart), findsNWidgets(4));
      expect(find.text('Sem movimento neste período'), findsWidgets);
      await snapshot(tester, 'report-zero-320');
      await tester.ensureVisible(find.text('Resultado'));
      await tester.tap(find.text('Resultado'));
      await tester.pumpAndSettle();
      final timeline = tester.widget<MoneyTimeline>(find.byType(MoneyTimeline));
      expect(timeline.title, 'Resultado por mês · 12 meses');
      expect(timeline.values, List.filled(12, 0));
      expect(timeline.labels.last, '12/2026');
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'finance plots signed amounts without future days and charts select values',
    (tester) async {
      await fonts(tester);
      await show(
        tester,
        FinanceOverview(
          records: [
            BusinessRecord(
              'a',
              'money',
              's',
              {'kind': 'income', 'value': 10000},
              1,
              DateTime(2026, 12, 18),
            ),
            BusinessRecord(
              'b',
              'money',
              's',
              {'kind': 'expense', 'value': 15000},
              1,
              DateTime(2026, 12, 19),
            ),
          ],
          format: money,
        ),
      );
      final chart = tester.widget<MoneyChart>(find.byType(MoneyChart));
      expect(chart.values.map((v) => v.value), [10000, 15000, -5000]);
      final timeline = tester.widget<MoneyTimeline>(find.byType(MoneyTimeline));
      expect(timeline.labels.last, '19/12');
      expect(timeline.values.length, 7);
      await tester.tap(find.text('Saldo dos movimentos'));
      await tester.pumpAndSettle();
      expect(find.text('Valor negativo'), findsOneWidget);
      await snapshot(tester, 'finance-loss-320');
      await tester.ensureVisible(find.byTooltip('Período anterior'));
      await tester.tap(find.byTooltip('Período anterior'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(MoneyTimeline),
          matching: find.text('100.00 MT'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'closed flock displays all birds and loss with responsive enlarged text',
    (tester) async {
      await fonts(tester);
      final flock = BusinessRecord(
        'f',
        'flock',
        's',
        {
          'initial': 100,
          'added': 0,
          'alive': 0,
          'sold': 80,
          'dead': 20,
          'out': 0,
          'cost': 300000,
          'value': 0,
          'revenue': 240000,
        },
        1,
        DateTime(2026, 12, 19),
      );
      await show(
        tester,
        FlockStatistics(
          flock: flock,
          events: const [],
          currency: 'MT',
          compact: true,
        ),
      );
      expect(find.text('Está em prejuízo'), findsOneWidget);
      expect(find.text('−600,00 MT'), findsOneWidget);
      await snapshot(tester, 'flock-loss-320');
      await tester.tap(find.text('Mortes'));
      await tester.pumpAndSettle();
      expect(find.text('20'), findsNWidgets(2));
      await show(
        tester,
        FlockStatistics(
          flock: flock,
          events: const [],
          currency: 'MT',
          compact: true,
        ),
        scale: 1.6,
        reduced: true,
      );
      expect(tester.takeException(), isNull);
      await show(tester, const ProfitInsight(result: 10000, currency: 'MT'));
      expect(find.text('Está a lucrar'), findsOneWidget);
    },
  );
}
