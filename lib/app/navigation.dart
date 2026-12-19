import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/foundation/foundation_service.dart';
import 'providers.dart';

void openSection(BuildContext context, String path) {
  if (GoRouterState.of(context).uri.toString() != path) context.push(path);
}

bool isPoultryPath(String path) =>
    path.startsWith('/poultry') ||
    [
      '/operations/poultry',
      '/operations/resources',
      '/operations/tasks',
    ].contains(path);
bool isShopPath(String path) =>
    path.startsWith('/shop/') ||
    [
      '/shop',
      '/sales',
      '/products',
      '/operations/stock',
      '/operations/movements',
      '/operations/purchases',
      '/operations/contacts',
      '/operations/finance',
      '/operations/cash',
      '/operations/reports',
      '/operations/sales_history',
    ].contains(path);

class AppMenu extends ConsumerWidget {
  const AppMenu({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(foundationProvider);
    if (!s.signedIn) return const SizedBox.shrink();
    final uri = GoRouter.maybeOf(context) == null
        ? Uri.parse('/home')
        : GoRouterState.of(context).uri;
    final poultry =
        isPoultryPath(uri.path) ||
        (!s.business!.commercial &&
            s.business!.poultry &&
            s.can(Capability.poultry));
    const color = Color(0xFFF3F7F1);
    Widget group(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 16, 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(color: color),
      ),
    );
    Widget item(String route, String name, IconData icon) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: ListTile(
        selected: uri.toString() == route,
        selectedTileColor: Colors.white.withValues(alpha: .15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        selectedColor: Colors.white,
        textColor: Colors.white,
        leading: Icon(icon, color: color),
        title: Text(name),
        onTap: () {
          Navigator.pop(context);
          openSection(context, route);
        },
      ),
    );
    Widget folder(String title, IconData icon, List<Widget> children) =>
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: ExpansionTile(
            key: PageStorageKey('menu-folder-$title'),
            leading: Icon(icon, color: color),
            title: Text(title),
            textColor: Colors.white,
            collapsedTextColor: Colors.white,
            iconColor: color,
            collapsedIconColor: color,
            children: children,
          ),
        );
    return Theme(
      data: Theme.of(context).copyWith(
        textTheme: Theme.of(context).textTheme
            .apply(bodyColor: Colors.white, displayColor: Colors.white),
        iconTheme: const IconThemeData(color: Colors.white),
        dividerColor: Colors.white24,
        listTileTheme: const ListTileThemeData(
          textColor: Colors.white,
          iconColor: Colors.white,
        ),
      ),
      child: Drawer(
        backgroundColor: const Color(0xFF123E33),
        child: SafeArea(
          child: ListView(
            primary: false,
            key: PageStorageKey('menu-${poultry ? 'poultry' : 'shop'}'),
            children: [
              Padding(
                padding: const EdgeInsets.all(24),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 27,
                      backgroundColor: const Color(0xFF2F9871),
                      foregroundColor: Colors.white,
                      child: Text(
                        s.currentUser!.name.characters.first.toUpperCase(),
                        style: const TextStyle(fontSize: 26),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.currentUser!.name,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            s.business!.name,
                            style: const TextStyle(
                              color: Color(0xFFD0DED5),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              item('/home', 'Início', Icons.home_outlined),
              if (!poultry && s.business!.commercial) ...[
                group('Loja'),
                item('/shop', 'Resumo', Icons.space_dashboard_outlined),
                if (s.can(Capability.sales))
                  item('/sales', 'Vender', Icons.point_of_sale),
                item('/products', 'Produtos', Icons.inventory_2_outlined),
                if (s.can(Capability.inventory))
                  folder('Stock', Icons.inventory_outlined, [
                    item(
                      '/operations/stock',
                      'Adicionar stock',
                      Icons.add_box_outlined,
                    ),
                    item(
                      '/operations/movements',
                      'Movimentos',
                      Icons.swap_vert,
                    ),
                    item(
                      '/operations/purchases',
                      'Compras',
                      Icons.local_mall_outlined,
                    ),
                  ]),
                if (s.can(Capability.finance))
                  item(
                    '/shop/debts',
                    'Dívidas',
                    Icons.account_balance_wallet_outlined,
                  ),
                folder('Contactos', Icons.people_outline, [
                  item(
                    '/operations/contacts?type=customer',
                    'Clientes',
                    Icons.person_outline,
                  ),
                  item(
                    '/operations/contacts?type=supplier',
                    'Fornecedores',
                    Icons.local_shipping_outlined,
                  ),
                ]),
                if (s.can(Capability.finance) || s.can(Capability.reports))
                  folder('Dinheiro', Icons.payments_outlined, [
                    if (s.can(Capability.finance)) ...[
                      item(
                        '/operations/finance',
                        'Despesas',
                        Icons.payments_outlined,
                      ),
                      item('/operations/cash', 'Caixa', Icons.point_of_sale),
                    ],
                    if (s.can(Capability.reports))
                      item(
                        '/operations/reports',
                        'Relatórios',
                        Icons.bar_chart,
                      ),
                  ]),
                if (s.can(Capability.sales))
                  item(
                    '/operations/sales_history',
                    'Vendas anteriores',
                    Icons.receipt_long,
                  ),
                if (s.can(Capability.settings))
                  item(
                    '/settings?module=shop',
                    'Definições da Loja',
                    Icons.settings_outlined,
                  ),
              ] else if (poultry && s.business!.poultry) ...[
                group('Frangos'),
                item('/poultry', 'Resumo', Icons.space_dashboard_outlined),
                item('/operations/poultry', 'Lotes', Icons.egg_outlined),
                folder('Cuidados', Icons.favorite_outline, [
                  item(
                    '/operations/resources?type=feed',
                    'Alimentação',
                    Icons.grass,
                  ),
                  item(
                    '/operations/resources?type=treatment',
                    'Medicamentos e vacinas',
                    Icons.medication_outlined,
                  ),
                  item(
                    '/operations/tasks?type=task',
                    'Tarefas',
                    Icons.checklist,
                  ),
                  item(
                    '/operations/tasks?type=equipment',
                    'Equipamentos',
                    Icons.water_drop_outlined,
                  ),
                ]),
                if (s.can(Capability.finance))
                  item(
                    '/poultry/debts',
                    'Dívidas',
                    Icons.account_balance_wallet_outlined,
                  ),
                folder('Histórico', Icons.history, [
                  item(
                    '/poultry/history?type=sale',
                    'Vendas',
                    Icons.sell_outlined,
                  ),
                  item(
                    '/poultry/history?type=cost',
                    'Despesas',
                    Icons.payments_outlined,
                  ),
                  item(
                    '/poultry/history?type=death',
                    'Mortalidade',
                    Icons.monitor_heart_outlined,
                  ),
                  item(
                    '/poultry/history',
                    'Todos os registos',
                    Icons.bar_chart,
                  ),
                ]),
              ],
              const Divider(),
              ListTile(
                leading: const Icon(Icons.lock_outline),
                title: const Text('Sair'),
                onTap: () {
                  Navigator.pop(context);
                  s.lock();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PrimaryNavigation extends ConsumerWidget {
  const PrimaryNavigation({super.key, required this.selected});
  final String selected;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(foundationProvider);
    if (!s.signedIn) return const SizedBox.shrink();
    final path = GoRouter.maybeOf(context) == null
        ? selected
        : GoRouterState.of(context).uri.path;
    final entries = <(String, String, IconData)>[
      ('/home', 'Início', Icons.home_rounded),
      if (isShopPath(path)) ...[
        ('/shop', 'Resumo', Icons.storefront_rounded),
        if (s.can(Capability.sales)) ('/sales', 'Vender', Icons.point_of_sale),
        ('/products', 'Produtos', Icons.inventory_2_outlined),
      ] else if (isPoultryPath(path)) ...[
        ('/poultry', 'Resumo', Icons.egg_outlined),
        ('/operations/poultry', 'Lotes', Icons.grid_view),
        ('/operations/tasks?type=task', 'Rotinas', Icons.checklist),
      ] else ...[
        ('/more', 'Mais', Icons.menu_rounded),
      ],
    ];
    if (isShopPath(path) || isPoultryPath(path)) {
      entries.add(('#menu', 'Menu', Icons.menu_rounded));
    }
    final index = entries.indexWhere((e) => e.$1 == selected);
    const colors = [
      Color(0xFF168A57),
      Color(0xFFF59A16),
      Color(0xFF3478F6),
      Color(0xFF8043EA),
    ];
    Widget navIcon(IconData icon, Color color, bool selected) =>
        AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: selected ? 42 : 38,
          height: selected ? 42 : 38,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: selected ? null : color.withValues(alpha: .09),
            gradient: selected
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color.lerp(color, Colors.white, .2)!, color],
                  )
                : null,
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: .22),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Icon(icon, color: selected ? Colors.white : color, size: 23),
        );
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: const Color(0xFF183B35).withValues(alpha: .07),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF183B35).withValues(alpha: .09),
            blurRadius: 22,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: NavigationBar(
          backgroundColor: Colors.white,
          indicatorColor: Colors.transparent,
          height: 76,
          selectedIndex: index < 0
              ? (isShopPath(path) || isPoultryPath(path) ? 1 : 0)
              : index,
          onDestinationSelected: (i) {
            if (entries[i].$1 == '#menu') {
              Scaffold.of(context).openDrawer();
            } else {
              openSection(context, entries[i].$1);
            }
          },
          destinations: [
            for (final (i, e) in entries.indexed)
              NavigationDestination(
                tooltip: e.$1 == '#menu' ? 'Abrir menu do módulo' : e.$2,
                icon: navIcon(e.$3, colors[i % colors.length], false),
                selectedIcon: navIcon(e.$3, colors[i % colors.length], true),
                label: e.$2,
              ),
          ],
        ),
      ),
    );
  }
}

class AppNavigationLeading extends StatelessWidget {
  const AppNavigationLeading({super.key});
  @override
  Widget build(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    final path = router == null ? '' : GoRouterState.of(context).uri.path;
    if (path == '/home') {
      return IconButton(
        tooltip: 'Menu',
        icon: const Icon(Icons.menu),
        onPressed: () => openSection(context, '/more'),
      );
    }
    final moduleRoot = ['/shop', '/poultry'].contains(path);
    if (!moduleRoot && Navigator.of(context).canPop()) {
      return const BackButton();
    }
    return IconButton(
      tooltip: 'Menu',
      icon: const Icon(Icons.menu),
      onPressed: () => Scaffold.of(context).openDrawer(),
    );
  }
}
