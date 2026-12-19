import '../features/products/catalog_tools_screen.dart';
import '../features/operations/stock_intake_screen.dart';
import '../features/operations/records_screen.dart';
import '../features/products/product_pricing_screen.dart';
import '../features/operations/debt_source_screen.dart';
import '../features/operations/poultry_history_screen.dart';
import '../features/operations/flock_detail_screen.dart';
import '../features/operations/debts_screen.dart';
import '../features/modules/module_dashboard.dart';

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
import '../features/data/sync_screen.dart';
import 'providers.dart';
import 'theme.dart';
import '../features/contacts/contacts_screen.dart';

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
          return path == '/setup' ||
                  path == '/data' ||
                  path == '/transfer' ||
                  path == '/sync'
              ? null
              : '/setup';
        }
        if (!service.signedIn) return path == '/login' ? null : '/login';
        if (path == '/setup' || path == '/login') return '/home';
        if (path == '/products' &&
            !service.business!.commercial &&
            !service.business!.poultry) {
          return '/home';
        }
        final permission = path.startsWith('/poultry/lot/')
            ? Capability.poultry
            : {
                '/establishments': Capability.establishments,
                '/users': Capability.users,
                '/audit': Capability.audit,
                '/settings': Capability.settings,
                '/sales': Capability.sales,
                '/operations/stock': Capability.inventory,
                '/shop/stock-intake': Capability.inventory,
                '/operations/purchases': Capability.inventory,
                '/operations/movements': Capability.inventory,
                '/operations/finance': Capability.finance,
                '/operations/debts': Capability.finance,
                '/shop/debts': Capability.finance,
                '/poultry/debts': Capability.finance,
                '/operations/cash': Capability.finance,
                '/poultry': Capability.poultry,
                '/poultry/history': Capability.poultry,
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
        GoRoute(
          path: '/records',
          builder: (_, state) =>
              RecordsScreen(recordId: state.uri.queryParameters['record']),
        ),
        GoRoute(
          path: '/poultry/lot/:id',
          builder: (_, state) =>
              FlockDetailScreen(flockId: state.pathParameters['id']!),
        ),
        for (final prefix in ['', '/shop', '/poultry'])
          GoRoute(
            path: '$prefix/debt/:id',
            builder: (_, state) =>
                DebtSourceScreen(debtId: state.pathParameters['id']!),
          ),
        GoRoute(
          path: '/poultry/history',
          builder: (_, state) => PoultryHistoryScreen(
            type: state.uri.queryParameters['type'] ?? '',
            flockId: state.uri.queryParameters['flock'] ?? '',
            storeId: state.uri.queryParameters['store'] ?? '',
          ),
        ),
        GoRoute(path: '/sync', builder: (_, _) => const SyncScreen()),
        GoRoute(path: '/transfer', builder: (_, _) => const TransferScreen()),
        GoRoute(path: '/data', builder: (_, _) => const DataScreen()),
        GoRoute(path: '/shop', builder: (_, _) => const ModuleDashboard()),
        GoRoute(
          path: '/poultry',
          builder: (_, _) => const ModuleDashboard(poultry: true),
        ),
        GoRoute(
          path: '/shop/stock-intake',
          builder: (_, state) => StockIntakeScreen(
            barcode: state.uri.queryParameters['barcode'] ?? '',
          ),
        ),
        for (final module in ['shop', 'poultry'])
          GoRoute(
            path: '/$module/debts',
            builder: (_, _) => DebtsScreen(module: module),
          ),
        GoRoute(path: '/sales', builder: (_, _) => const SalesScreen()),
        for (final section in operationTitles.keys)
          GoRoute(
            path: '/operations/$section',
            builder: (_, state) => section == 'debts'
                ? const DebtsScreen()
                : section == 'contacts'
                ? ContactsScreen(type: state.uri.queryParameters['type'] ?? '')
                : OperationsScreen(
                    section: section,
                    newFlock: state.uri.queryParameters['new'] == '1',
                    type: state.uri.queryParameters['type'] ?? '',
                  ),
          ),
        GoRoute(
          path: '/shop/categories',
          builder: (_, _) => const CatalogToolsScreen(categories: true),
        ),
        GoRoute(
          path: '/shop/compare',
          builder: (_, _) => const CatalogToolsScreen(),
        ),
        GoRoute(
          path: '/products',
          builder: (_, state) => CatalogScreen(
            category: state.uri.queryParameters['category'] ?? '',
          ),
        ),
        GoRoute(path: '/pricing', builder: (_, _) => const PricingScreen()),
        GoRoute(
          path: '/pricing/service',
          builder: (_, _) => const PricingScreen(initialMode: 'service'),
        ),
        GoRoute(
          path: '/pricing/food',
          builder: (_, _) => const PricingScreen(initialMode: 'food'),
        ),
        GoRoute(
          path: '/pricing/product',
          builder: (_, _) => const ProductPricingScreen(),
        ),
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
    if (state == AppLifecycleState.resumed) service.checkIdle();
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
