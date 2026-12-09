import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/foundation/foundation_service.dart';
import 'providers.dart';

/// The same everyday destinations on phone, tablet and computer.
class PrimaryNavigation extends ConsumerWidget {
  const PrimaryNavigation({super.key, required this.selected});
  final String selected;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(foundationProvider);
    if (!s.signedIn) return const SizedBox.shrink();
    final entries = <(String, String, IconData)>[
      ('/home', 'Início', Icons.home_rounded),
      if (s.business!.commercial && s.can(Capability.sales))
        ('/sales', 'Vender', Icons.shopping_bag_rounded),
      if (s.business!.commercial || s.business!.poultry)
        ('/products', 'Produtos', Icons.storefront_rounded),
      ('/more', 'Mais', Icons.menu_rounded),
    ];
    final index = entries.indexWhere((e) => e.$1 == selected);
    return NavigationBar(
      selectedIndex: index < 0 ? entries.length - 1 : index,
      onDestinationSelected: (i) {
        if (entries[i].$1 != selected) context.go(entries[i].$1);
      },
      destinations: [
        for (final e in entries)
          NavigationDestination(icon: Icon(e.$3), label: e.$2),
      ],
    );
  }
}
