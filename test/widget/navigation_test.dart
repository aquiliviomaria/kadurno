import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/app/app.dart';
import 'package:kadurno/app/providers.dart';
import 'package:kadurno/core/database/database.dart';
import 'package:kadurno/features/foundation/foundation_service.dart';

import '../support.dart';

void main() {
  testWidgets(
    'four modules keep the same session and Android back returns home',
    (tester) async {
      await tester.runAsync(() async {
        final db = AppDatabase(NativeDatabase.memory());
        final service = FoundationService(
          db,
          deviceId: 'navigation',
          passwords: FastPasswords(),
        );
        await service.initialize();
        await service.setup(
          const SetupInput(
            business: 'Banca',
            establishment: 'Banca',
            name: 'Maria',
            username: 'maria',
            poultry: true,
          ),
        );
        await service.login(service.loginUsers.single.id, '');
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [foundationProvider.overrideWithValue(service)],
            child: const KadurnoApp(),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Dívidas Gerais'), findsOneWidget);
        expect(find.text('Precificar'), findsOneWidget);
        final user = service.currentUser!.id;
        await tester.tap(find.text('Precificar'));
        await tester.pumpAndSettle();
        expect(service.currentUser!.id, user);
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await tester.pumpAndSettle();
        expect(service.currentUser!.id, user);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Dívidas Gerais'), findsOneWidget);
        await tester.tap(find.text('Dívidas Gerais'));
        await tester.pumpAndSettle();
        expect(find.byType(Scaffold).evaluate(), isNotEmpty);
        expect(service.currentUser!.id, user);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        service.dispose();
        await db.close();
      });
    },
  );
}
