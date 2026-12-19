import 'package:flutter/material.dart';

import '../../app/components.dart';
import '../../app/theme.dart';

/// Fourteen daily buckets: seven visible days and seven comparison days.
class BusinessTrend extends StatelessWidget {
  const BusinessTrend({
    super.key,
    required this.days,
    required this.title,
    required this.format,
    required this.now,
    this.increaseIsGood = true,
  });
  final Map<String, int> days;
  final String title;
  final String Function(int) format;
  final DateTime now;
  final bool increaseIsGood;

  @override
  Widget build(BuildContext context) {
    final today = DateTime(now.year, now.month, now.day);
    final dates = List.generate(
      14,
      (i) => today.subtract(Duration(days: 13 - i)),
    );
    final values = [
      for (final d in dates) days[d.toIso8601String().substring(0, 10)] ?? 0,
    ];
    final previous = values.take(7).fold<int>(0, (a, b) => a + b);
    final current = values.skip(7).fold<int>(0, (a, b) => a + b);
    final visible = values.skip(7).toList();
    final max = visible.fold<int>(1, (a, b) => b.abs() > a ? b.abs() : a);
    final delta = current - previous;
    final tone = delta == 0
        ? KadurnoTheme.green
        : (delta > 0) == increaseIsGood
        ? KadurnoTheme.success
        : KadurnoTheme.debt;
    final change = previous == 0
        ? (current == 0
              ? 'Sem movimento nos dois períodos'
              : 'Período anterior sem movimento')
        : '${delta >= 0 ? '+' : ''}${(delta * 100 / previous.abs()).toStringAsFixed(1)}% face aos 7 dias anteriores';
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            format(current),
            style: const TextStyle(
              fontSize: 27,
              fontWeight: FontWeight.w800,
              color: KadurnoTheme.green,
            ),
          ),
          Text(
            'Últimos 7 dias · $change',
            style: TextStyle(fontSize: 12, color: tone),
          ),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Tooltip(
                    message:
                        '${dates[i + 7].day}/${dates[i + 7].month}: ${format(visible[i])}',
                    child: Semantics(
                      label:
                          '${dates[i + 7].day}/${dates[i + 7].month}: ${format(visible[i])}',
                      child: Column(
                        children: [
                          SizedBox(
                            height: 88,
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: Container(
                                height: visible[i] == 0
                                    ? 3
                                    : 8 + visible[i].abs() / max * 80,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8),
                                  color: visible[i] < 0
                                      ? KadurnoTheme.debt
                                      : (i == 6
                                            ? KadurnoTheme.orange
                                            : KadurnoTheme.success),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${dates[i + 7].day}/${dates[i + 7].month}',
                            style: const TextStyle(fontSize: 10),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (visible.every((v) => v == 0))
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text('Ainda sem registos neste período.'),
            ),
        ],
      ),
    );
  }
}
