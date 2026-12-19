import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/components.dart';
import '../../app/financial_charts.dart';
import '../../app/motion.dart';
import '../../app/theme.dart';
import '../../core/money/money.dart';
import '../foundation/foundation_service.dart';
import 'business_trend.dart';

class ProfitInsight extends StatelessWidget {
  const ProfitInsight({
    super.key,
    required this.result,
    required this.currency,
    this.provisional = false,
  });
  final int result;
  final String currency;
  final bool provisional;
  @override
  Widget build(BuildContext context) {
    final color = result < 0
        ? KadurnoTheme.debt
        : result > 0
        ? KadurnoTheme.success
        : KadurnoTheme.blue;
    return MotionEntrance(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .09),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            MotionIllustration(
              key: ValueKey(result),
              child: Icon(
                result < 0
                    ? Icons.trending_down
                    : result > 0
                    ? Icons.trending_up
                    : Icons.horizontal_rule,
                color: color,
                size: 36,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    result < 0
                        ? 'Está em prejuízo'
                        : result > 0
                        ? 'Está a lucrar'
                        : 'Sem lucro nem prejuízo',
                    style: TextStyle(color: color, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${result < 0 ? '−' : ''}${Money(result.abs()).format(currency)}',
                    style: TextStyle(
                      fontSize: 23,
                      color: color,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    provisional
                        ? 'Estimativa · lote em criação'
                        : 'Resultado das operações',
                    style: TextStyle(color: color, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class FlockBalance extends StatefulWidget {
  const FlockBalance({super.key, required this.flock});
  final BusinessRecord flock;
  @override
  State<FlockBalance> createState() => _FlockBalanceState();
}

class _FlockBalanceState extends State<FlockBalance> {
  int? selected;
  @override
  Widget build(BuildContext context) {
    final f = widget.flock;
    final entries = [
      ChartValue(
        'Vivas',
        f.number('alive'),
        KadurnoTheme.success,
        Icons.egg_outlined,
      ),
      ChartValue(
        'Vendidas',
        f.number('sold'),
        KadurnoTheme.blue,
        Icons.shopping_cart_outlined,
      ),
      ChartValue(
        'Mortes',
        f.number('dead'),
        KadurnoTheme.debt,
        Icons.heart_broken_outlined,
      ),
      ChartValue(
        'Outras saídas',
        f.number('out'),
        KadurnoTheme.terracotta,
        Icons.logout,
      ),
    ];
    final total = f.number('initial') + f.number('added');
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow =
            constraints.maxWidth < 270 ||
            MediaQuery.textScalerOf(context).scale(1) > 1.4;
        final ring = SizedBox(
          width: 112,
          height: 112,
          child: Stack(
            alignment: Alignment.center,
            children: [
              TweenAnimationBuilder<double>(
                key: ValueKey(entries.map((e) => e.value).join(':')),
                tween: Tween(begin: 0, end: 1),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 750),
                curve: Curves.easeOutCubic,
                builder: (_, progress, _) => CustomPaint(
                  size: const Size(112, 112),
                  painter: _FlockRing(entries, progress),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: 72,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${selected == null ? total : entries[selected!].value}',
                            maxLines: 1,
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Text(
                          selected == null
                              ? 'Entradas'
                              : entries[selected!].label,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
        final legend = Column(
          children: [
            for (final (i, entry) in entries.indexed)
              InkWell(
                onTap: () =>
                    setState(() => selected = selected == i ? null : i),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 7,
                  ),
                  child: Row(
                    children: [
                      MotionIllustration(
                        key: ValueKey('$i:${entry.value}:${selected == i}'),
                        gentle: i == 2,
                        child: Icon(entry.icon, color: entry.color, size: 21),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(entry.label)),
                      Text(
                        '${entry.value}',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: entry.color,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: narrow
              ? Column(children: [ring, const SizedBox(height: 12), legend])
              : Row(
                  children: [
                    ring,
                    const SizedBox(width: 12),
                    Expanded(child: legend),
                  ],
                ),
        );
      },
    );
  }
}

class _FlockRing extends CustomPainter {
  _FlockRing(this.entries, this.progress);
  final List<ChartValue> entries;
  final double progress;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(7, 7, size.width - 14, size.height - 14);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11
      ..strokeCap = StrokeCap.butt;
    canvas.drawOval(rect, paint..color = const Color(0xFFE4EAE5));
    final total = entries.fold<int>(0, (n, e) => n + e.value);
    if (total <= 0) return;
    var angle = -math.pi / 2;
    for (final entry in entries) {
      final sweep = entry.value / total * math.pi * 2;
      canvas.drawArc(
        rect,
        angle,
        sweep * progress,
        false,
        paint..color = entry.color,
      );
      angle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _FlockRing old) =>
      old.progress != progress || old.entries != entries;
}

class FlockStatistics extends StatelessWidget {
  const FlockStatistics({
    super.key,
    required this.flock,
    required this.events,
    required this.currency,
    this.compact = false,
    this.showBalance = true,
    this.showInsight = true,
  });
  final BusinessRecord flock;
  final List<BusinessRecord> events;
  final String currency;
  final bool compact, showBalance, showInsight;
  @override
  Widget build(BuildContext context) {
    final r = flock;
    final received = r.number('initial') + r.number('added');
    final mortality = received == 0 ? 0 : r.number('dead') * 100 / received;
    // Birds still in the flock remain inventory, rather than a realised loss.
    final result = r.number('revenue') - r.number('cost') + r.number('value');
    String money(int n) =>
        '${n < 0 ? '−' : ''}${Money(n.abs()).format(currency)}';
    final days = <String, int>{};
    for (final e in events.where(
      (e) => e.text('flock') == r.id && e.text('kind') == 'sale',
    )) {
      final day = e.text('date').split('T').first;
      days[day] = (days[day] ?? 0) + e.number('value');
    }
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showBalance) FlockBalance(flock: r),
          if (showInsight)
            ProfitInsight(
              result: result,
              currency: currency,
              provisional: !r.isClosedFlock,
            ),
          if (!compact) ...[
            const SizedBox(height: 16),
            MoneyChart(
              title: 'Custos e resultado do lote',
              format: money,
              values: [
                ChartValue(
                  'Vendas',
                  r.number('revenue'),
                  KadurnoTheme.success,
                  Icons.sell_outlined,
                ),
                ChartValue(
                  'Custos reconhecidos',
                  r.number('cost') - r.number('value'),
                  KadurnoTheme.orange,
                  Icons.receipt_long,
                ),
                ChartValue(
                  'Aves em criação',
                  r.number('value'),
                  KadurnoTheme.blue,
                  Icons.egg_outlined,
                ),
                ChartValue(
                  'Resultado estimado',
                  result,
                  result < 0 ? KadurnoTheme.debt : KadurnoTheme.purple,
                  Icons.savings_outlined,
                ),
              ],
            ),
            const SizedBox(height: 12),
            BusinessTrend(
              days: days,
              title: 'Vendas deste lote',
              format: money,
              now: DateTime.now(),
            ),
            ExpansionTile(
              title: const Text('Mais detalhes'),
              children: [
                ListTile(
                  title: const Text('Mortalidade'),
                  trailing: Text('${mortality.toStringAsFixed(1)}%'),
                ),
                ListTile(
                  title: const Text('Investimento acumulado'),
                  subtitle: Text(money(r.number('cost'))),
                ),
                ListTile(
                  title: const Text('Falta recuperar do investimento'),
                  subtitle: Text(
                    money(
                      (r.number('cost') - r.number('revenue')).clamp(
                        0,
                        Money.maxMinor,
                      ),
                    ),
                  ),
                ),
                if (r.text('notes').isNotEmpty)
                  ListTile(
                    title: const Text('Observações'),
                    subtitle: Text(r.text('notes')),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
