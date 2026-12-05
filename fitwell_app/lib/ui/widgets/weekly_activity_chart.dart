import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/formatters.dart';
import '../../domain/stats.dart';

/// Bar chart of [DayValue]s with the current bar highlighted.
class ActivityBarChart extends StatelessWidget {
  const ActivityBarChart({
    super.key,
    required this.values,
    required this.color,
    this.labelFormat = 'E',
    this.unit = 'min',
    this.highlightLast = false,
    this.goalLine,
    this.height = 170,
  });

  final List<DayValue> values;
  final Color color;
  final String labelFormat; // DateFormat pattern for the x axis
  final String unit;
  final bool highlightLast;
  final double? goalLine;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final today = dateOnly(DateTime.now());
    final maxV = values.fold<double>(goalLine ?? 0, (m, v) => v.value > m ? v.value : m);
    final maxY = maxV <= 0 ? 10.0 : maxV * 1.2;
    final fmt = DateFormat(labelFormat);

    return SizedBox(
      height: height,
      child: BarChart(
        BarChartData(
          maxY: maxY,
          alignment: BarChartAlignment.spaceAround,
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: maxY / 4,
            getDrawingHorizontalLine: (_) => FlLine(color: scheme.outlineVariant.withValues(alpha: 0.4), strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
          extraLinesData: goalLine == null
              ? null
              : ExtraLinesData(horizontalLines: [
                  HorizontalLine(y: goalLine!, color: color.withValues(alpha: 0.6), strokeWidth: 1.5, dashArray: [6, 4])
                ]),
          titlesData: FlTitlesData(
            leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 26,
                getTitlesWidget: (x, meta) {
                  final i = x.toInt();
                  if (i < 0 || i >= values.length) return const SizedBox.shrink();
                  return SideTitleWidget(
                    meta: meta,
                    child: Text(fmt.format(values[i].day),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                  );
                },
              ),
            ),
          ),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (_) => scheme.inverseSurface,
              getTooltipItem: (group, _, rod, _) => BarTooltipItem(
                '${rod.toY.round()} $unit',
                TextStyle(color: scheme.onInverseSurface, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < values.length; i++)
              BarChartGroupData(x: i, barRods: [
                BarChartRodData(
                  toY: values[i].value,
                  width: values.length > 8 ? 10 : 16,
                  borderRadius: BorderRadius.circular(6),
                  color: (highlightLast ? i == values.length - 1 : values[i].day == today)
                      ? color
                      : color.withValues(alpha: 0.45),
                  backDrawRodData: BackgroundBarChartRodData(
                      show: true, toY: maxY, color: scheme.surfaceContainerHighest.withValues(alpha: 0.5)),
                ),
              ]),
          ],
        ),
      ),
    );
  }
}
