import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/foundation/foundation_service.dart';
import '../features/foundation/login_screen.dart';
import '../features/foundation/setup_screen.dart';
import '../features/foundation/workspace_screen.dart';
import '../features/products/pricing_screen.dart';
import '../features/products/catalog_screen.dart';
import '../features/operations/operations_screen.dart';
import '../features/operations/sales_screen.dart';
import '../features/data/data_screen.dart';
import '../features/data/transfer_screen.dart';
import 'providers.dart';
import 'theme.dart';

class KadurnoApp extends ConsumerStatefulWidget {
  const KadurnoApp({super.key});
  @override
  ConsumerState<KadurnoApp> createState() => _KadurnoAppState();
}

class _KadurnoAppState extends ConsumerState<KadurnoApp>
    with WidgetsBindingObserver {
  late final FoundationService service;
  late final GoRouter router;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    service = ref.read(foundationProvider);
    router = GoRouter(
      initialLocation: '/home',
      refreshListenable: service,
      redirect: (context, state) {
        final path = state.uri.path;
        if (!service.configured) {
          return path == '/setup' || path == '/data' || path == '/transfer'
              ? null
              : '/setup';
        }
        if (!service.signedIn) return path == '/login' ? null : '/login';
        if (path == '/setup' || path == '/login') return '/home';
        if ((path == '/pricing' || path == '/products') &&
            !service.business!.commercial &&
            !service.business!.poultry) {
          return '/home';
        }
        final permission = {
          '/establishments': Capability.establishments,
          '/users': Capability.users,
          '/audit': Capability.audit,
          '/settings': Capability.settings,
          '/sales': Capability.sales,
          '/operations/stock': Capability.inventory,
          '/operations/finance': Capability.finance,
          '/operations/debts': Capability.finance,
          '/operations/cash': Capability.finance,
          '/operations/poultry': Capability.poultry,
          '/operations/resources': Capability.poultry,
          '/operations/tasks': Capability.poultry,
          '/operations/reports': Capability.reports,
          '/operations/sales_history': Capability.sales,
        }[path];
        if (permission != null && !service.can(permission)) return '/home';
        if ((path == '/users' || path == '/data' || path == '/transfer') &&
            service.currentUser!.role != 'ADMIN') {
          return '/home';
        }
        return null;
      },
      routes: [
        GoRoute(path: '/transfer', builder: (_, _) => const TransferScreen()),
        GoRoute(path: '/data', builder: (_, _) => const DataScreen()),
        GoRoute(path: '/sales', builder: (_, _) => const SalesScreen()),
        for (final section in operationTitles.keys)
          GoRoute(
            path: '/operations/$section',
            builder: (_, _) => OperationsScreen(section: section),
          ),
        GoRoute(path: '/products', builder: (_, _) => const CatalogScreen()),
        GoRoute(path: '/pricing', builder: (_, _) => const PricingScreen()),
        GoRoute(path: '/setup', builder: (_, _) => const SetupScreen()),
        GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
        for (final section in [
          'home',
          'more',
          'establishments',
          'users',
          'audit',
          'settings',
        ])
          GoRoute(
            path: '/$section',
            builder: (_, _) => WorkspaceScreen(section: section),
          ),
      ],
    );
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(onKey);
    timer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => service.checkIdle(),
    );
  }

  bool onKey(KeyEvent event) {
    service.touch();
    return false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      if (!service.externalActivityActive) service.lock();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(onKey);
    timer?.cancel();
    router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => service.touch(),
    onPointerSignal: (_) => service.touch(),
    child: MaterialApp.router(
      title: 'Kadurno',
      debugShowCheckedModeBanner: false,
      theme: KadurnoTheme.create(Brightness.light),
      darkTheme: KadurnoTheme.create(Brightness.dark),
      themeMode: ThemeMode.light,
      locale: const Locale('pt'),
      supportedLocales: const [Locale('pt')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: router,
    ),
  );
}
