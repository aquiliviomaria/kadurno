import 'package:flutter/material.dart';

import '../../app/financial_charts.dart';
import '../../app/theme.dart';
import '../foundation/foundation_service.dart';

class FinancialReportView extends StatefulWidget {
  const FinancialReportView({
    super.key,
    required this.report,
    required this.format,
    this.end,
  });
  final Json report;
  final String Function(int) format;
  final DateTime? end;
  @override
  State<FinancialReportView> createState() => _FinancialReportViewState();
}

class _FinancialReportViewState extends State<FinancialReportView> {
  bool profit = false;
  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    final months = [
      for (final m in r['months'] as List? ?? [])
        Map<String, dynamic>.from(m as Map),
    ];
    final end = widget.end?.subtract(const Duration(days: 1)) ?? DateTime.now();
    final dates = List.generate(
      12,
      (i) => DateTime(end.year, end.month - 11 + i),
    );
    final byMonth = {for (final m in months) label(m, 'month'): m};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MoneyChart(
          title: 'Resultado registado',
          caption: 'Período seleccionado',
          format: widget.format,
          values: [
            ChartValue(
              'Receitas',
              amount(r, 'revenue'),
              KadurnoTheme.success,
              Icons.shopping_cart_outlined,
            ),
            ChartValue(
              'Custo do vendido',
              amount(r, 'cogs'),
              KadurnoTheme.orange,
              Icons.inventory_2_outlined,
            ),
            ChartValue(
              'Despesas e perdas',
              amount(r, 'expense'),
              KadurnoTheme.purple,
              Icons.receipt_long,
            ),
            ChartValue(
              'Lucro / prejuízo',
              amount(r, 'profit'),
              amount(r, 'profit') < 0
                  ? KadurnoTheme.debt
                  : KadurnoTheme.success,
              Icons.savings_outlined,
            ),
          ],
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Receitas'),
              selected: !profit,
              onSelected: (_) => setState(() => profit = false),
            ),
            ChoiceChip(
              label: const Text('Resultado'),
              selected: profit,
              onSelected: (_) => setState(() => profit = true),
            ),
          ],
        ),
        const SizedBox(height: 8),
        MoneyTimeline(
          title: '${profit ? 'Resultado' : 'Receitas'} por mês · 12 meses',
          labels: [for (final date in dates) '${date.month}/${date.year}'],
          values: [
            for (final date in dates)
              (() {
                final m =
                    byMonth['${date.year}-${date.month.toString().padLeft(2, '0')}'] ??
                    <String, dynamic>{};
                return amount(m, 'revenue') -
                    (profit ? amount(m, 'cogs') + amount(m, 'expense') : 0);
              })(),
          ],
          format: widget.format,
          color: profit ? KadurnoTheme.purple : KadurnoTheme.success,
        ),
        const SizedBox(height: 16),
        MoneyChart(
          title: 'Dinheiro e património',
          caption: 'Saldo do período · dívidas e stock actuais',
          format: widget.format,
          values: [
            ChartValue(
              'Entradas menos saídas',
              amount(r, 'cash'),
              KadurnoTheme.blue,
              Icons.account_balance_wallet_outlined,
            ),
            ChartValue(
              'Por receber agora',
              amount(r, 'receive'),
              KadurnoTheme.orange,
              Icons.call_received,
            ),
            ChartValue(
              'Por pagar agora',
              amount(r, 'pay'),
              KadurnoTheme.debt,
              Icons.call_made,
            ),
            ChartValue(
              'Produtos disponíveis',
              amount(r, 'stockValue'),
              KadurnoTheme.purple,
              Icons.inventory_outlined,
            ),
          ],
        ),
        const SizedBox(height: 16),
        ranking(
          'Produtos mais vendidos',
          r['products'] as List? ?? [],
          Icons.shopping_bag_outlined,
        ),
        const SizedBox(height: 16),
        ranking(
          'Vendas por pessoa',
          r['users'] as List? ?? [],
          Icons.people_outline,
        ),
      ],
    );
  }

  Widget ranking(String title, List raw, IconData icon) {
    final rows = [
      for (final entry in raw) Map<String, dynamic>.from(entry as Map),
    ]..sort((a, b) => amount(b, 'revenue').compareTo(amount(a, 'revenue')));
    return Column(
      children: [
        MoneyChart(
          title: title,
          format: widget.format,
          values: rows.isEmpty
              ? [ChartValue('Sem registos', 0, KadurnoTheme.blue, icon)]
              : [
                  for (final (i, r) in rows.take(5).indexed)
                    ChartValue(
                      label(r, 'name'),
                      amount(r, 'revenue'),
                      [
                        KadurnoTheme.success,
                        KadurnoTheme.orange,
                        KadurnoTheme.blue,
                        KadurnoTheme.purple,
                      ][i % 4],
                      icon,
                    ),
                ],
        ),
        if (rows.length > 5)
          ExpansionTile(
            title: const Text('Ver todos'),
            children: [
              for (final row in rows)
                ListTile(
                  title: Text(label(row, 'name')),
                  trailing: Text(widget.format(amount(row, 'revenue'))),
                ),
            ],
          ),
      ],
    );
  }
}

class FinanceOverview extends StatelessWidget {
  const FinanceOverview({
    super.key,
    required this.records,
    required this.format,
  });
  final List<BusinessRecord> records;
  final String Function(int) format;
  static bool incoming(BusinessRecord r) =>
      ['income', 'owner_in', 'xitique_in'].contains(r.text('kind'));
  @override
  Widget build(BuildContext context) {
    var received = 0, spent = 0;
    final days = <String, int>{};
    for (final record in records) {
      final value = record.number('value');
      if (incoming(record)) {
        received += value;
      } else {
        spent += value;
      }
      final date = record.createdAt.toLocal().toIso8601String().substring(
        0,
        10,
      );
      days[date] = (days[date] ?? 0) + (incoming(record) ? value : -value);
    }
    final sorted = days.keys.toList()..sort();
    final end = sorted.isEmpty ? DateTime.now() : DateTime.parse(sorted.last);
    final first = sorted.isEmpty ? end : DateTime.parse(sorted.first);
    final start = end.difference(first).inDays < 6
        ? DateTime(end.year, end.month, end.day - 6)
        : first;
    // Always retain zero days; long periods are aggregated into months.
    final monthly = end.difference(start).inDays > 60;
    final dates = monthly
        ? List.generate(
            (end.year - start.year) * 12 + end.month - start.month + 1,
            (i) => DateTime(start.year, start.month + i),
          )
        : List.generate(
            end.difference(start).inDays + 1,
            (i) => start.add(Duration(days: i)),
          );
    final buckets = <String, int>{};
    for (final entry in days.entries) {
      final key = monthly ? entry.key.substring(0, 7) : entry.key;
      buckets[key] = (buckets[key] ?? 0) + entry.value;
    }
    return Column(
      children: [
        MoneyChart(
          title: 'Movimentos de dinheiro',
          caption: 'Movimentos manuais do período',
          format: format,
          values: [
            ChartValue(
              'Entradas',
              received,
              KadurnoTheme.success,
              Icons.south_west_rounded,
            ),
            ChartValue(
              'Saídas',
              spent,
              KadurnoTheme.orange,
              Icons.north_east_rounded,
            ),
            ChartValue(
              'Saldo dos movimentos',
              received - spent,
              received < spent ? KadurnoTheme.debt : KadurnoTheme.blue,
              Icons.account_balance_wallet_outlined,
            ),
          ],
        ),
        const SizedBox(height: 16),
        MoneyTimeline(
          title: 'Entradas − saídas',
          labels: [
            for (final date in dates)
              monthly
                  ? '${date.month}/${date.year}'
                  : '${date.day}/${date.month}',
          ],
          values: [
            for (final date in dates)
              buckets[date.toIso8601String().substring(0, monthly ? 7 : 10)] ??
                  0,
          ],
          format: format,
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
