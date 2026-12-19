import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/components.dart';
import '../../app/financial_charts.dart';
import '../../app/illustrations.dart';
import '../../app/navigation.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../foundation/foundation_service.dart';
import '../operations/home_alerts.dart';
import '../operations/operations_screen.dart';
import 'business_trend.dart';
import 'flock_statistics.dart';

class ModuleDashboard extends ConsumerStatefulWidget {
  const ModuleDashboard({super.key, this.poultry = false});
  final bool poultry;
  @override
  ConsumerState<ModuleDashboard> createState() => _ModuleDashboardState();
}

class _ModuleDashboardState extends ConsumerState<ModuleDashboard> {
  late final FoundationService s;
  late Future<Json> data;
  String period = 'today';
  String poultryMetric = 'sale';
  DateTime? start, end;
  @override
  void initState() {
    super.initState();
    s = ref.read(foundationProvider);
    data = load();
    s.addListener(onServiceChanged);
  }

  void onServiceChanged() {
    if (s.signedIn) refresh();
  }

  @override
  void dispose() {
    s.removeListener(onServiceChanged);
    super.dispose();
  }

  Future<Json> load() async {
    final service = s;
    if (widget.poultry) {
      final flocks = await service.records('flock');
      if (!mounted) return {};
      final events = await service.records('flock_event');
      if (!mounted) return {};
      final tasks = await service.records('task');
      return {'flocks': flocks, 'events': events, 'tasks': tasks};
    }
    if (!service.can(Capability.reports)) return {};
    final now = DateTime.now(),
        today = DateTime(
          DateTime.now().year,
          DateTime.now().month,
          DateTime.now().day,
        );
    final from = switch (period) {
      'week' => today.subtract(const Duration(days: 6)),
      'month' => DateTime(now.year, now.month),
      'year' => DateTime(now.year),
      'custom' => start!,
      _ => today,
    };
    final summary = await service.shopSummary(
      from,
      period == 'custom' ? end! : today.add(const Duration(days: 1)),
    );
    final trend = await service.shopSummary(
      today.subtract(const Duration(days: 13)),
      today.add(const Duration(days: 1)),
    );
    return {...summary, 'trend': trend['days']};
  }

  void refresh() {
    if (mounted) {
      setState(() {
        data = load();
      });
    }
  }

  Future<void> open(String path) async {
    await context.push(path);
    if (mounted && s.signedIn) refresh();
  }

  Widget link(String title, String path, IconData icon) {
    final color = switch (path) {
      '/sales' => const Color(0xFF0BA94B),
      '/products' => KadurnoTheme.blue,
      '/operations/stock' => KadurnoTheme.orange,
      _ => KadurnoTheme.purple,
    };
    final wide = MediaQuery.textScalerOf(context).scale(14) > 20;
    final available = MediaQuery.sizeOf(context).width.clamp(0.0, 1100.0) - 32;
    return SizedBox(
      width:
          (available - (widget.poultry || wide ? 8 : 24)) /
          (widget.poultry || wide ? 2 : 4),
      child: Material(
        color: Color.lerp(color, Colors.white, .88),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => open(path),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 13),
            child: Column(
              children: [
                ColourIcon(icon, color: color, size: 27),
                const SizedBox(height: 9),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget metric(String name, String value, {Color? color}) {
    final tone =
        color ??
        switch (name) {
          'Total recebido' => KadurnoTheme.purple,
          'Resultado estimado' => KadurnoTheme.orange,
          'Frangos actuais' => KadurnoTheme.orange,
          'Mortalidade' => KadurnoTheme.debt,
          'Custos acumulados' => const Color(0xFFE9A800),
          'Vendas' => const Color(0xFF69B633),
          _ => KadurnoTheme.blue,
        };
    final icon = switch (name) {
      'Total recebido' => Icons.shopping_cart_rounded,
      'Resultado estimado' => Icons.account_balance_wallet_rounded,
      'Mortalidade' => Icons.heart_broken_rounded,
      'Frangos actuais' => Icons.egg_rounded,
      'Custos acumulados' => Icons.monetization_on_rounded,
      'Produtos esgotados' => Icons.warning_rounded,
      'Vendas' => Icons.auto_graph_rounded,
      _ => Icons.inventory_2_rounded,
    };
    return SizedBox(
      width: MediaQuery.textScalerOf(context).scale(14) > 20
          ? MediaQuery.sizeOf(context).width.clamp(0.0, 1100.0) - 32
          : (MediaQuery.sizeOf(context).width.clamp(0.0, 1100.0) - 44) / 2,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
          child: Column(
            children: [
              if (name == 'Frangos actuais')
                const IllustratedIcon('chicken', size: 36)
              else
                Icon(
                  icon,
                  color: tone,
                  size: 32,
                  shadows: [
                    Shadow(
                      color: tone.withValues(alpha: .18),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
              const SizedBox(height: 6),
              Text(
                name,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: tone == KadurnoTheme.debt ? tone : null,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: name == 'Produtos esgotados' ? tone : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String money(int n) => signedMoney(n, s.business!.currency);
  Future<void> selectPeriod(String value) async {
    if (value == 'custom') {
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2000),
        lastDate: DateTime.now().add(const Duration(days: 366)),
        helpText: 'Escolher período',
        saveText: 'Escolher',
      );
      if (range == null || !mounted) return;
      start = range.start;
      end = range.end.add(const Duration(days: 1));
    }
    setState(() {
      period = value;
      data = load();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: const AppMenu(),
    appBar: AppBar(
      leadingWidth: 56,
      leading: const AppNavigationLeading(),
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IllustratedIcon(widget.poultry ? 'chicken' : 'shop', size: 32),
          const SizedBox(width: 8),
          Text(widget.poultry ? 'Frangos' : 'Loja'),
        ],
      ),
      actions: [
        if (!widget.poultry && s.can(Capability.reports))
          PopupMenuButton<String>(
            tooltip: 'Período das vendas',
            icon: const Icon(
              Icons.bar_chart_rounded,
              color: KadurnoTheme.success,
            ),
            onSelected: selectPeriod,
            itemBuilder: (_) => [
              for (final e in const {
                'today': 'Hoje',
                'week': 'Semana',
                'month': 'Mês',
                'custom': 'Personalizado',
              }.entries)
                PopupMenuItem(value: e.key, child: Text(e.value)),
            ],
          ),
        if (widget.poultry)
          IconButton(
            onPressed: refresh,
            tooltip: 'Actualizar',
            icon: const Icon(
              Icons.bar_chart_rounded,
              color: KadurnoTheme.success,
            ),
          ),
      ],
    ),
    bottomNavigationBar: PrimaryNavigation(
      selected: widget.poultry ? '/poultry' : '/shop',
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              FutureBuilder<Json>(
                future: data,
                builder: (context, snap) {
                  if (snap.hasError) {
                    return ErrorNotice(friendlyError(snap.error!));
                  }
                  if (!snap.hasData) {
                    return const ContentSkeleton();
                  }
                  final d = snap.data!;
                  if (widget.poultry) return poultrySummary(d);
                  if (d.isEmpty) {
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        if (s.can(Capability.sales))
                          link('Nova venda', '/sales', Icons.point_of_sale),
                        link(
                          'Produtos',
                          '/products',
                          Icons.inventory_2_outlined,
                        ),
                        if (s.can(Capability.inventory))
                          link(
                            'Adicionar stock',
                            '/operations/stock',
                            Icons.add_box_outlined,
                          ),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SummaryBanner(
                        label: period == 'today'
                            ? 'Vendas de hoje'
                            : 'Vendas neste período',
                        value: money(amount(d, 'revenue')),
                        caption: period == 'today'
                            ? 'Hoje · ${DateTime.now().day}/${DateTime.now().month}'
                            : 'Ver período no gráfico acima',
                        icon: Icons.shopping_bag_outlined,
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          metric(
                            'Total recebido',
                            money(amount(d, 'received')),
                          ),
                          metric(
                            'Resultado estimado',
                            money(amount(d, 'profit')),
                            color: amount(d, 'profit') < 0
                                ? KadurnoTheme.debt
                                : KadurnoTheme.orange,
                          ),
                          metric(
                            'Produtos esgotados',
                            '${(d['empty'] as List).length} produtos',
                            color: KadurnoTheme.debt,
                          ),
                          metric(
                            'Stock baixo',
                            '${(d['low'] as List).length} produtos',
                            color: KadurnoTheme.orange,
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Acções rápidas',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (s.can(Capability.sales))
                            link('Nova venda', '/sales', Icons.point_of_sale),
                          link(
                            'Produtos',
                            '/products',
                            Icons.inventory_2_outlined,
                          ),
                          if (s.can(Capability.inventory))
                            link(
                              'Adicionar stock',
                              '/operations/stock',
                              Icons.add_box_outlined,
                            ),
                          if (s.can(Capability.sales))
                            link(
                              'Histórico',
                              '/operations/sales_history',
                              Icons.receipt_long,
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      ProfitInsight(
                        result: amount(d, 'profit'),
                        currency: s.business!.currency,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Estatísticas e tendências',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      BusinessTrend(
                        days: Map<String, int>.from(d['trend'] as Map),
                        title: 'Vendas da Loja',
                        format: money,
                        now: DateTime.now(),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          metric('Vendas realizadas', '${amount(d, 'sales')}'),
                          metric('Por receber', money(amount(d, 'receive'))),
                        ],
                      ),
                      if (s.can(Capability.finance))
                        TextButton.icon(
                          onPressed: () => open('/shop/debts'),
                          icon: const Icon(
                            Icons.account_balance_wallet_outlined,
                          ),
                          label: const Text('Dívidas da Loja'),
                        ),
                      MoneyChart(
                        title: 'Custos e resultado estimado',
                        format: money,
                        values: [
                          ChartValue(
                            'Vendas',
                            amount(d, 'revenue'),
                            KadurnoTheme.success,
                            Icons.shopping_cart_outlined,
                          ),
                          ChartValue(
                            'Custo vendido',
                            amount(d, 'cogs'),
                            KadurnoTheme.orange,
                            Icons.inventory_2_outlined,
                          ),
                          ChartValue(
                            'Despesas',
                            amount(d, 'expense'),
                            KadurnoTheme.purple,
                            Icons.receipt_long,
                          ),
                          ChartValue(
                            'Resultado estimado',
                            amount(d, 'profit'),
                            amount(d, 'profit') < 0
                                ? KadurnoTheme.debt
                                : KadurnoTheme.success,
                            Icons.savings_outlined,
                          ),
                        ],
                      ),
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: const Text('Sobre o resultado estimado'),
                        children: [
                          Text(
                            d['incomplete'] == true
                                ? 'Há vendas sem custo conhecido. O resultado é uma estimativa incompleta.'
                                : 'Resultado estimado = vendas − custo vendido − despesas. Dinheiro recebido e retiradas pessoais são movimentos separados.',
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
  Widget poultrySummary(Json d) {
    final flocks = d['flocks'] as List<BusinessRecord>;
    final active = flocks.where((r) => !r.isClosedFlock).toList();
    final events = d['events'] as List<BusinessRecord>;
    final tasks = (d['tasks'] as List<BusinessRecord>)
        .where((r) => r.data['done'] != true)
        .toList();
    int sum(String key) => flocks.fold(0, (v, r) => v + r.number(key));
    final total = sum('initial') + sum('added'), dead = sum('dead');
    final days = <String, int>{};
    for (final e in events.where((e) => e.text('kind') == poultryMetric)) {
      final day = e.text('date').split('T').first;
      days[day] =
          (days[day] ?? 0) +
          (poultryMetric == 'death' ? e.number('count') : e.number('value'));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'O que pretende registar hoje?',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text('Escolha o lote activo'),
        const SizedBox(height: 12),
        if (active.isEmpty)
          SectionCard(
            child: Column(
              children: [
                const IllustratedIcon('chicken', size: 64),
                Text(
                  flocks.isEmpty
                      ? 'Comece o seu primeiro lote.'
                      : 'Todos os lotes terminaram.',
                ),
                FilledButton.icon(
                  onPressed: () => open('/operations/poultry?new=1'),
                  icon: const Icon(Icons.add),
                  label: const Text('Criar lote'),
                ),
              ],
            ),
          ),
        for (final flock in active) ...[
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 8,
              ),
              leading: const IllustratedIcon('chicken', size: 48),
              title: Text(
                flock.text('name'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text('${flock.number('alive')} aves disponíveis'),
              trailing: const Icon(
                Icons.chevron_right_rounded,
                color: KadurnoTheme.green,
              ),
              onTap: () => open('/poultry/lot/${flock.id}'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 16),
            child: FlockStatistics(
              flock: flock,
              events: events,
              currency: s.business!.currency,
              compact: true,
            ),
          ),
        ],
        Row(
          children: [
            Expanded(
              child: TextButton.icon(
                onPressed: () => open('/operations/poultry'),
                icon: const Icon(Icons.egg_outlined),
                label: Text('Lotes activos (${active.length})'),
              ),
            ),
            TextButton.icon(
              onPressed: () => open('/operations/poultry?new=1'),
              icon: const Icon(Icons.add),
              label: const Text('Novo lote'),
            ),
          ],
        ),
        if (tasks.isNotEmpty)
          Card(
            child: ListTile(
              leading: const ColourIcon(
                Icons.notifications_active_rounded,
                color: KadurnoTheme.orange,
              ),
              title: Text('${tasks.length} tarefas pendentes'),
              subtitle: Text(
                tasks.first.text('name').isEmpty
                    ? tasks.first.text('title')
                    : tasks.first.text('name'),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => open('/operations/tasks?type=task'),
            ),
          ),
        const SizedBox(height: 20),
        Text(
          'Estatísticas e tendências',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        MoneyChart(
          title: 'Custos e resultado dos lotes',
          format: money,
          values: [
            ChartValue(
              'Vendas',
              sum('revenue'),
              KadurnoTheme.success,
              Icons.sell_outlined,
            ),
            ChartValue(
              'Custos reconhecidos',
              sum('cost') - sum('value'),
              KadurnoTheme.orange,
              Icons.receipt_long,
            ),
            ChartValue(
              'Aves em criação',
              sum('value'),
              KadurnoTheme.blue,
              Icons.egg_outlined,
            ),
            ChartValue(
              'Resultado estimado',
              sum('revenue') - sum('cost') + sum('value'),
              KadurnoTheme.purple,
              Icons.savings_outlined,
            ),
          ],
        ),
        const SizedBox(height: 12),
        ProfitInsight(
          result: sum('revenue') - sum('cost') + sum('value'),
          currency: s.business!.currency,
          provisional: active.isNotEmpty,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            metric('Frangos actuais', '${sum('alive')}'),
            metric(
              'Mortalidade',
              '$dead · ${total == 0 ? '0' : (dead * 100 / total).toStringAsFixed(1)}%',
            ),
            metric('Custos acumulados', money(sum('cost'))),
            metric('Vendas', money(sum('revenue'))),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final e in const {
              'sale': 'Vendas',
              'death': 'Mortalidade',
            }.entries)
              ChoiceChip(
                label: Text(e.value),
                selected: poultryMetric == e.key,
                onSelected: (_) => setState(() => poultryMetric = e.key),
              ),
          ],
        ),
        const SizedBox(height: 8),
        BusinessTrend(
          days: days,
          title: poultryMetric == 'death'
              ? 'Mortalidade diária'
              : 'Vendas de frangos',
          format: poultryMetric == 'death' ? (n) => '$n aves' : money,
          now: DateTime.now(),
          increaseIsGood: poultryMetric != 'death',
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            link('Alimentação', '/operations/resources?type=feed', Icons.grass),
            link(
              'Medicamentos',
              '/operations/resources?type=treatment',
              Icons.medication_outlined,
            ),
            link('Histórico', '/poultry/history', Icons.history),
            if (s.can(Capability.finance))
              link(
                'Dívidas',
                '/poultry/debts',
                Icons.account_balance_wallet_outlined,
              ),
          ],
        ),
        HomeAlerts(service: s, poultry: true),
      ],
    );
  }
}
