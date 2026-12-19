import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/app/components.dart';

/// Finite skeleton animation must not be used as a database completion signal.
Future<void> settleData(WidgetTester tester, {bool realAsync = false}) async {
  await tester.pumpAndSettle();
  for (
    var i = 0;
    i < 300 && find.byType(ContentSkeleton).evaluate().isNotEmpty;
    i++
  ) {
    if (realAsync) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    } else {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    await tester.pumpAndSettle();
  }
  expect(
    find.byType(ContentSkeleton),
    findsNothing,
    reason: 'The database read did not complete.',
  );
}
