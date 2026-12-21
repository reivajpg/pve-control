import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../features/cluster/models/cluster_models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

class MetricProgressBar extends StatelessWidget {
  final String label;
  final String trailing;
  final double ratio;
  final Color? color;

  const MetricProgressBar({
    super.key,
    required this.label,
    required this.trailing,
    required this.ratio,
    this.color,
  });

  Color _resolveColor(BuildContext context, double value) {
    if (color != null) return color!;
    if (value >= 0.9) return AppTheme.statusDanger;
    if (value >= 0.75) return AppTheme.statusWarning;
    return Theme.of(context).colorScheme.primary;
  }

  @override
  Widget build(BuildContext context) {
    final clamped = ratio.clamp(0.0, 1.0);
    final barColor = _resolveColor(context, clamped);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            Text(
              trailing,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: clamped,
            minHeight: 7,
            color: barColor,
            backgroundColor:
                Theme.of(context).colorScheme.surfaceContainerHighest,
          ),
        ),
      ],
    );
  }
}

enum RrdChartSeries { cpu, memory }

class RrdMetricsChartCard extends StatefulWidget {
  final List<RrdDataPoint> points;
  final RrdTimeframe timeframe;
  final ValueChanged<RrdTimeframe> onTimeframeChanged;
  final bool isLoading;

  const RrdMetricsChartCard({
    super.key,
    required this.points,
    required this.timeframe,
    required this.onTimeframeChanged,
    this.isLoading = false,
  });

  @override
  State<RrdMetricsChartCard> createState() => _RrdMetricsChartCardState();
}

class _RrdMetricsChartCardState extends State<RrdMetricsChartCard> {
  RrdChartSeries _series = RrdChartSeries.cpu;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final lineColor = _series == RrdChartSeries.cpu
        ? colorScheme.primary
        : colorScheme.tertiary;

    final spots = <FlSpot>[];
    for (var i = 0; i < widget.points.length; i++) {
      final point = widget.points[i];
      final y = _series == RrdChartSeries.cpu
          ? point.cpuPercent
          : point.memPercent;
      spots.add(FlSpot(i.toDouble(), y));
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Métricas RRD',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const Spacer(),
                SegmentedButton<RrdChartSeries>(
                  segments: const [
                    ButtonSegment(
                      value: RrdChartSeries.cpu,
                      label: Text('CPU'),
                    ),
                    ButtonSegment(
                      value: RrdChartSeries.memory,
                      label: Text('RAM'),
                    ),
                  ],
                  selected: {_series},
                  onSelectionChanged: (selection) {
                    setState(() => _series = selection.first);
                  },
                  showSelectedIcon: false,
                ),
              ],
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: RrdTimeframe.values.map((tf) {
                  final selected = tf == widget.timeframe;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(tf.label),
                      selected: selected,
                      onSelected: (_) => widget.onTimeframeChanged(tf),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 190,
              child: widget.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : spots.length < 2
                      ? const Center(
                          child: Text('Sin suficientes datos RRD para mostrar.'),
                        )
                      : LineChart(
                          LineChartData(
                            minY: 0,
                            maxY: 100,
                            gridData: FlGridData(
                              show: true,
                              horizontalInterval: 25,
                              drawVerticalLine: false,
                              getDrawingHorizontalLine: (_) => FlLine(
                                color:
                                    colorScheme.outlineVariant.withAlpha(102),
                                strokeWidth: 1,
                              ),
                            ),
                            borderData: FlBorderData(show: false),
                            titlesData: FlTitlesData(
                              topTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false),
                              ),
                              rightTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false),
                              ),
                              leftTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  reservedSize: 38,
                                  interval: 25,
                                  getTitlesWidget: (val, _) => Text(
                                    '${val.toInt()}%',
                                    style:
                                        Theme.of(context).textTheme.labelSmall,
                                  ),
                                ),
                              ),
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  interval:
                                      (spots.length / 4).clamp(1, 100).toDouble(),
                                  getTitlesWidget: (val, _) {
                                    final idx = val.toInt();
                                    if (idx < 0 || idx >= widget.points.length) {
                                      return const SizedBox.shrink();
                                    }
                                    return Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(
                                        PveFormatters.shortTime(
                                          widget.points[idx].time,
                                        ),
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall,
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            lineBarsData: [
                              LineChartBarData(
                                spots: spots,
                                isCurved: true,
                                barWidth: 2.5,
                                color: lineColor,
                                dotData: const FlDotData(show: false),
                                belowBarData: BarAreaData(
                                  show: true,
                                  color: lineColor.withAlpha(41),
                                ),
                              ),
                            ],
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
