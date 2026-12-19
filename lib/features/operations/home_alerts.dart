import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../foundation/foundation_service.dart';

class HomeAlerts extends StatefulWidget {
  const HomeAlerts({super.key, required this.service, this.poultry = false});
  final FoundationService service;
  final bool poultry;
  @override
  State<HomeAlerts> createState() => _HomeAlertsState();
}

class _HomeAlertsState extends State<HomeAlerts> {
  late Future<List<(String, String)>> pending;
  @override
  void initState() {
    super.initState();
    pending = load();
    widget.service.addListener(reload);
  }

  void reload() {
    if (mounted && widget.service.signedIn) {
      setState(() {
        pending = load();
      });
    }
  }

  @override
  void dispose() {
    widget.service.removeListener(reload);
    super.dispose();
  }

  Future<List<(String, String)>> load() async {
    final s = widget.service, alerts = <(String, String)>[];
    if (!s.signedIn) return alerts;
    final date = DateTime.now().toIso8601String().substring(0, 10);
    if (!widget.poultry &&
        s.business!.commercial &&
        s.can(Capability.inventory)) {
      final stock = await s.stock();
      if (!mounted) return alerts;
      final meta = await s.records('product_meta');
      if (!mounted) return alerts;
      for (final p in stock) {
        final min =
            meta
                .where((r) => r.text('product') == p['id'])
                .firstOrNull
                ?.number('minimum') ??
            0;
        if (amount(p, 'quantity') <= min) {
          alerts.add((
            '${p['name']}: ${amount(p, 'quantity') == 0 ? 'acabou' : 'está a acabar'}',
            'stock',
          ));
        }
        final expiry = DateTime.tryParse(label(p, 'expires'));
        if (expiry != null &&
            expiry.isBefore(DateTime.now().add(const Duration(days: 8)))) {
          alerts.add((
            '${p['name']}: verificar validade ${p['expires']}',
            'stock',
          ));
        }
      }
    }
    if (!mounted) return alerts;
    if (!widget.poultry && s.business!.finance && s.can(Capability.finance)) {
      for (final debt in await s.records('debt')) {
        if (debt.number('paid') < debt.number('total') &&
            debt.text('due').isNotEmpty &&
            debt.text('due').compareTo(date) <= 0) {
          alerts.add((
            'Pagamento previsto: ${debt.text('description')}',
            'debts',
          ));
        }
      }
      if (!mounted) return alerts;
      for (final r in await s.records('recurring')) {
        if (r.text('due').compareTo(date) <= 0) {
          alerts.add(('Despesa a pagar: ${r.text('name')}', 'finance'));
        }
      }
    }
    if (!mounted) return alerts;
    if (widget.poultry && s.business!.poultry && s.can(Capability.poultry)) {
      for (final r in await s.records('task')) {
        if (r.data['done'] != true && r.text('due').compareTo(date) <= 0) {
          alerts.add(('${r.text('name')} · ${r.text('period')}', 'tasks'));
        }
      }
    }
    return alerts;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<(String, String)>>(
    future: pending,
    builder: (context, snapshot) {
      if (!snapshot.hasData || snapshot.data!.isEmpty) {
        return const SizedBox.shrink();
      }
      return Card(
        child: ExpansionTile(
          initiallyExpanded: false,
          leading: const Icon(Icons.notifications_active_outlined),
          title: Text('Precisa de atenção (${snapshot.data!.length})'),
          children: [
            for (final alert in snapshot.data!.take(8))
              ListTile(
                title: Text(alert.$1),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/operations/${alert.$2}'),
              ),
          ],
        ),
      );
    },
  );
}
