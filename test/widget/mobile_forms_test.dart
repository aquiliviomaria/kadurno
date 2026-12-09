import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/features/operations/operation_form.dart';

void main() {
  testWidgets(
    'phone form chooses dates and saves the original storage format',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 780);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Map<String, String>? saved;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('pt'),
          supportedLocales: const [Locale('pt')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => operationForm(
                  context,
                  'Receber pagamento',
                  const [
                    OperationField('value', 'Valor'),
                    OperationField('date', 'Data', initial: '2026-12-08'),
                    OperationField(
                      'due',
                      'Próximo pagamento',
                      initial: '2026-12-15',
                      optional: true,
                    ),
                  ],
                  (values) async {
                    saved = values;
                  },
                ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        tester.widget<Dialog>(find.byType(Dialog)).insetPadding,
        EdgeInsets.zero,
      );
      final valueField = find.widgetWithText(TextFormField, 'Valor');
      await tester.enterText(valueField, '12,50');
      expect(
        tester
            .widget<TextField>(
              find.descendant(of: valueField, matching: find.byType(TextField)),
            )
            .keyboardType,
        const TextInputType.numberWithOptions(decimal: true),
      );
      await tester.tap(find.text('08/12/2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('9'));
      await tester.tap(find.text('Escolher'));
      await tester.pumpAndSettle();
      expect(find.text('09/12/2026'), findsOneWidget);
      await tester.tap(find.byTooltip('Retirar data'));
      await tester.pumpAndSettle();
      expect(find.text('15/12/2026'), findsNothing);
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(saved, {'value': '12,50', 'date': '2026-12-09', 'due': ''});
      expect(tester.takeException(), isNull);
    },
  );
}
