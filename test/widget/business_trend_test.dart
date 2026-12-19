import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/features/modules/business_trend.dart';

void main() {
  testWidgets(
    'trend compares complete seven-day periods and excludes older records',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BusinessTrend(
              title: 'Vendas da Loja',
              now: DateTime(2026, 12, 16),
              days: const {
                '2026-12-16': 15000,
                '2026-12-10': 5000,
                '2026-12-09': 10000,
                '2026-12-02': 999999,
              },
              format: (value) => '${(value / 100).toStringAsFixed(2)} MT',
            ),
          ),
        ),
      );
      expect(find.text('200.00 MT'), findsOneWidget);
      expect(
        find.textContaining('+100.0% face aos 7 dias anteriores'),
        findsOneWidget,
      );
      expect(find.byTooltip('16/12: 150.00 MT'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
