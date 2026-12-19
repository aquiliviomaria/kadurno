import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'components.dart';
import 'motion.dart';
import 'theme.dart';

class ChartValue {
  const ChartValue(this.label, this.value, this.color, this.icon);
  final String label;
  final int value;
  final Color color;
  final IconData icon;
}

/// A shared, signed scale: zero stays on the axis and losses extend left.
class MoneyChart extends StatefulWidget {
  const MoneyChart({
    super.key,
    required this.title,
    required this.values,
    required this.format,
    this.caption,
  });
  final String title;
  final String? caption;
  final List<ChartValue> values;
  final String Function(int) format;
  @override
  State<MoneyChart> createState() => _MoneyChartState();
}

class _MoneyChartState extends State<MoneyChart> {
  int? selected;
  @override
  Widget build(BuildContext context) {
    final signed = widget.values.any((e) => e.value < 0);
    final maximum = widget.values.fold<int>(
      1,
      (n, e) => math.max(n, e.value.abs()),
    );
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const MotionIllustration(
                child: Icon(
                  Icons.bar_chart_rounded,
                  color: KadurnoTheme.success,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          if (widget.caption != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                widget.caption!,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          const SizedBox(height: 18),
          for (final (i, entry) in widget.values.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Semantics(
                button: true,
                selected: selected == i,
                label: '${entry.label}: ${widget.format(entry.value)}',
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () =>
                      setState(() => selected = selected == i ? null : i),
                  child: AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: entry.color.withValues(
                        alpha: selected == i ? .12 : .035,
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            MotionIllustration(
                              key: ValueKey(
                                '$i:${selected == i}:${entry.value}',
                              ),
                              child: Icon(
                                entry.icon,
                                color: entry.color,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                entry.label,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            widget.format(entry.value),
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: entry.value < 0
                                  ? KadurnoTheme.debt
                                  : entry.color,
                            ),
                          ),
                        ),
                        LayoutBuilder(
                          builder: (context, constraints) =>
                              TweenAnimationBuilder<double>(
                                tween: Tween(
                                  begin: 0,
                                  end: entry.value / maximum,
                                ),
                                duration:
                                    MediaQuery.disableAnimationsOf(context)
                                    ? Duration.zero
                                    : const Duration(milliseconds: 650),
                                curve: Curves.easeOutCubic,
                                builder: (_, value, _) {
                                  final origin = signed
                                      ? constraints.maxWidth / 2
                                      : 0.0;
                                  final width =
                                      value.abs() *
                                      constraints.maxWidth /
                                      (signed ? 2 : 1);
                                  return SizedBox(
                                    height: 18,
                                    child: Stack(
                                      children: [
                                        Positioned.fill(
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: entry.color.withValues(
                                                alpha: .07,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                          ),
                                        ),
                                        if (width > 0)
                                          Positioned(
                                            left: value < 0
                                                ? origin - width
                                                : origin,
                                            width: width,
                                            top: 1,
                                            bottom: 1,
                                            child: DecoratedBox(
                                              decoration: BoxDecoration(
                                                gradient: LinearGradient(
                                                  colors: [
                                                    entry.color.withValues(
                                                      alpha: .6,
                                                    ),
                                                    entry.color,
                                                  ],
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                            ),
                                          ),
                                        Positioned(
                                          left: origin,
                                          top: 0,
                                          bottom: 0,
                                          child: Container(
                                            width: 1,
                                            color: Colors.black26,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                        ),
                        if (selected == i)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              entry.value == 0
                                  ? 'Sem movimento'
                                  : entry.value < 0
                                  ? 'Valor negativo'
                                  : 'Valor positivo',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (widget.values.every((e) => e.value == 0))
            const Text(
              'Sem movimento neste período',
              style: TextStyle(fontSize: 12),
            ),
        ],
      ),
    );
  }
}

/// Interactive time series, including a labelled zero axis for empty periods.
class MoneyTimeline extends StatefulWidget {
  const MoneyTimeline({
    super.key,
    required this.title,
    required this.labels,
    required this.values,
    required this.format,
    this.color = KadurnoTheme.success,
  });
  final String title;
  final List<String> labels;
  final List<int> values;
  final String Function(int) format;
  final Color color;
  @override
  State<MoneyTimeline> createState() => _MoneyTimelineState();
}

class _MoneyTimelineState extends State<MoneyTimeline> {
  int? selected;
  @override
  Widget build(BuildContext context) {
    final values = widget.values.isEmpty ? [0] : widget.values;
    final labels = widget.labels.isEmpty ? ['Agora'] : widget.labels;
    final index = (selected ?? values.length - 1).clamp(0, values.length - 1);
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          Row(
            children: [
              IconButton(
                tooltip: 'Período anterior',
                onPressed: index > 0
                    ? () => setState(() => selected = index - 1)
                    : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Column(
                    children: [
                      Text(labels[index]),
                      Text(
                        widget.format(values[index]),
                        style: TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w800,
                          color: values[index] < 0
                              ? KadurnoTheme.debt
                              : widget.color,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Período seguinte',
                onPressed: index < values.length - 1
                    ? () => setState(() => selected = index + 1)
                    : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) => GestureDetector(
              onTapDown: (event) => setState(
                () => selected =
                    ((event.localPosition.dx - 12) /
                            math.max(1, constraints.maxWidth - 24) *
                            (values.length - 1))
                        .round()
                        .clamp(0, values.length - 1),
              ),
              child: TweenAnimationBuilder<double>(
                key: ValueKey('${widget.title}:${values.join(',')}'),
                tween: Tween(begin: 0, end: 1),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 650),
                curve: Curves.easeOutCubic,
                builder: (_, progress, _) => CustomPaint(
                  size: Size(constraints.maxWidth, 140),
                  painter: _TimelinePainter(
                    values,
                    index,
                    widget.color,
                    progress,
                  ),
                ),
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(labels.first, style: const TextStyle(fontSize: 11)),
              if (labels.length > 1)
                Text(labels.last, style: const TextStyle(fontSize: 11)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            values.every((v) => v == 0)
                ? 'Sem movimento neste período'
                : 'Toque no gráfico para ver o valor',
            style: const TextStyle(fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _TimelinePainter extends CustomPainter {
  _TimelinePainter(this.values, this.selected, this.color, this.progress);
  final List<int> values;
  final int selected;
  final Color color;
  final double progress;
  @override
  void paint(Canvas canvas, Size size) {
    final low = values.fold<int>(0, math.min).toDouble();
    final high = math.max(1, values.fold<int>(0, math.max)).toDouble();
    double y(double value) =>
        12 + (high - value) / (high - low) * (size.height - 24);
    double x(int i) => values.length == 1
        ? size.width / 2
        : 12 + i * (size.width - 24) / (values.length - 1);
    final axis = Paint()
      ..color = Colors.black12
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, y(0)), Offset(size.width, y(0)), axis);
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final point = Offset(x(i), y(values[i] * progress));
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
    final point = Offset(x(selected), y(values[selected] * progress));
    canvas.drawLine(Offset(point.dx, 0), Offset(point.dx, size.height), axis);
    canvas.drawCircle(point, 8, Paint()..color = color.withValues(alpha: .18));
    canvas.drawCircle(
      point,
      4,
      Paint()..color = values[selected] < 0 ? KadurnoTheme.debt : color,
    );
  }

  @override
  bool shouldRepaint(covariant _TimelinePainter old) =>
      old.values != values ||
      old.selected != selected ||
      old.color != color ||
      old.progress != progress;
}
