import 'pump_data.dart';

import 'package:kadurno/app/components.dart';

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
  late AppDatabase db;
  late FoundationService service;
  final capture = GlobalKey();
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    service = FoundationService(
      db,
      deviceId: 'widget-device',
      passwords: FastPasswords(),
    );
    await service.initialize();
  });
  tearDown(() async {
    service.dispose();
    await db.close();
  });

  Future<void> mount(WidgetTester tester, Size size) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    // Flutter's bundled Roboto improves local preview readability; tests also work without it.
    final sdk = Platform.environment['FLUTTER_ROOT'];
    if (sdk != null) {
      final file = File(
        '$sdk/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
      );
      if (file.existsSync()) {
        final loader = FontLoader('Roboto')
          ..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
        await loader.load();
        final icons = File(
          '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
        );
        if (icons.existsSync()) {
          await (FontLoader('MaterialIcons')..addFont(
                Future.value(ByteData.sublistView(icons.readAsBytesSync())),
              ))
              .load();
        }
      }
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [foundationProvider.overrideWithValue(service)],
        child: RepaintBoundary(key: capture, child: const KadurnoApp()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> screenshot(WidgetTester tester, String name) async {
    final boundary =
        capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File('build/previews/$name.png');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  testWidgets(
    'onboarding works on a narrow phone and validates required fields',
    (tester) async {
      await mount(tester, const Size(390, 844));
      expect(find.text('Vamos começar'), findsOneWidget);
      await screenshot(tester, 'onboarding-phone');
      await tester.ensureVisible(find.text('Começar'));
      await tester.tap(find.text('Começar'));
      await tester.pumpAndSettle();
      expect(find.text('Preencha este campo.'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final withPassword in [true, false]) {
    testWidgets('complete setup and login (password: $withPassword)', (
      tester,
    ) async {
      await mount(tester, const Size(1280, 1000));
      Future<void> fill(String label, String text) async {
        final field = find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == label,
        );
        await tester.ensureVisible(field);
        await tester.enterText(field, text);
      }

      await fill('Nome da loja ou banca', 'Negócio de teste');
      await fill('O seu nome', 'Maria');
      if (withPassword) {
        await tester.tap(find.text('Usar uma senha (opcional)'));
        await tester.pumpAndSettle();
        await fill('Senha (opcional)', 'senha12345');
        await fill('Repita a senha', 'senha12345');
      }
      await tester.ensureVisible(find.text('Começar'));
      await tester.tap(find.text('Começar'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 100 && !service.configured; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();
      expect(
        service.configured,
        isTrue,
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data)
            .join(' | '),
      );
      expect(find.text('Bem-vindo de volta'), findsOneWidget);
      expect(service.business!.name, 'Negócio de teste');
      expect(service.signedIn, isFalse);
      await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Maria').last);
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(TextField, 'Senha'),
        withPassword ? findsOneWidget : findsNothing,
      );
      if (withPassword) await fill('Senha', 'senha12345');
      await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
      for (var i = 0; i < 100 && !service.signedIn; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();
      expect(service.signedIn, isTrue);
      expect(service.establishments.single.name, 'Negócio de teste');
      expect(service.currentUser!.requiresPassword, withPassword);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('tablet overview, price calculator and locking are functional', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await service.setup(setup);
      await signInAdmin(service);
    });
    await mount(tester, const Size(1280, 900));
    expect(find.text('Loja'), findsOneWidget);
    expect(find.text('Frangos'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await screenshot(tester, 'overview-tablet');
    await tester.tap(find.text('Precificar'));
    await settleData(tester);
    final materials = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.labelText == 'Materiais (MT)',
    );
    final margin = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.labelText == 'Margem (%)',
    );
    await tester.ensureVisible(materials);
    await tester.enterText(materials, '100');
    await tester.ensureVisible(margin);
    await tester.enterText(margin, '20');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Calcular'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Calcular'));
    await tester.pumpAndSettle();
    expect(find.text('125,00 MT'), findsOneWidget);
    service.lock();
    await tester.pumpAndSettle();
    expect(find.text('Bem-vindo de volta'), findsOneWidget);
    expect(find.text('125,00 MT'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'catalogue creates a product through the form and filters results',
    (tester) async {
      await tester.runAsync(() async {
        await service.setup(setup);
        await signInAdmin(service);
      });
      await mount(tester, const Size(1280, 1000));
      await tester.tap(find.text('Loja'));
      await settleData(tester);
      await tester.tap(find.text('Produtos').first);
      await tester.pump();
      for (var i = 0; i < 100; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
        if (find.byType(ContentSkeleton).evaluate().isEmpty) break;
      }
      await tester.pumpAndSettle();
      await tester.tap(find.text('Novo produto'));
      await tester.pumpAndSettle();
      Future<void> fill(String label, String value) async {
        final field = find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == label,
        );
        await tester.ensureVisible(field);
        await tester.enterText(field, value);
      }

      await fill('Nome do produto', 'Arroz de teste');
      await fill('Quanto custou (MZN)', '65');
      await fill('Preço de venda (MZN)', '85');
      await tester.ensureVisible(find.text('Mais opções'));
      await tester.tap(find.text('Mais opções'));
      await tester.pumpAndSettle();
      await fill('Categoria', 'Cereais');
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Guardar'));
      await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
      for (
        var i = 0;
        i < 100 &&
            (find.byType(AlertDialog).evaluate().isNotEmpty ||
                find.byType(ContentSkeleton).evaluate().isNotEmpty);
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Arroz de teste'), findsOneWidget);
      await screenshot(tester, 'catalog-tablet');
      await fill('Procurar produto', 'inexistente');
      await tester.pumpAndSettle();
      expect(
        find.text('Nenhum produto corresponde à pesquisa.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('seller sees no administration destinations on tablet', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await service.setup(setup);
      await signInAdmin(service);
      await service.saveUser(
        name: 'Carlos',
        username: 'carlos',
        role: 'SELLER',
        password: 'vendedor123',
      );
      final user = service.users.firstWhere((u) => u.username == 'carlos');
      await service.logout();
      await service.login(user.id, 'vendedor123');
    });
    await mount(tester, const Size(1024, 768));
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    expect(find.text('Quem me ajuda'), findsNothing);
    expect(find.text('As minhas lojas'), findsNothing);
    expect(find.byType(NavigationRail), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('mobile layout uses light theme even when system is dark', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await service.setup(setup);
      await signInAdmin(service);
    });
    tester.platformDispatcher.textScaleFactorTestValue = 1.7;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await mount(tester, const Size(360, 800));
    expect(
      Theme.of(tester.element(find.byType(Scaffold).first)).brightness,
      Brightness.light,
    );
    await screenshot(tester, 'overview-mobile-light');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
