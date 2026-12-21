import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../features/cluster/models/cluster_models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

class SectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;

  const SectionHeader({super.key, required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, right: 4, bottom: 8),
      child: Row(
        children: [
          Text(
            title.toUpperCase(),
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const Spacer(),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const StatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(32),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withAlpha(90)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
          ] else ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(shape: BoxShape.circle, color: color),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}

class MetricProgressBar extends StatelessWidget {
  final String label;
  final String trailing;
  final double ratio;
  final Color? color;
  final bool compact;

  const MetricProgressBar({
    super.key,
    required this.label,
    required this.trailing,
    required this.ratio,
    this.color,
    this.compact = false,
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
            Flexible(
              child: Text(
                label,
                style: compact
                    ? Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        )
                    : Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              trailing,
              style: (compact
                      ? Theme.of(context).textTheme.labelSmall
                      : Theme.of(context).textTheme.bodySmall)
                  ?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        SizedBox(height: compact ? 3 : 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: clamped,
            minHeight: compact ? 5 : 7,
            color: barColor,
            backgroundColor:
                Theme.of(context).colorScheme.surfaceContainerHighest,
          ),
        ),
      ],
    );
  }
}

class CircularMetricGauge extends StatelessWidget {
  final String label;
  final String valueText;
  final String? subtitle;
  final double ratio;
  final Color? color;

  const CircularMetricGauge({
    super.key,
    required this.label,
    required this.valueText,
    this.subtitle,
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
    final gaugeColor = _resolveColor(context, clamped);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 68,
          height: 68,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CircularProgressIndicator(
                value: clamped,
                strokeWidth: 6.5,
                strokeCap: StrokeCap.round,
                color: gaugeColor,
                backgroundColor:
                    Theme.of(context).colorScheme.surfaceContainerHighest,
              ),
              Center(
                child: Text(
                  valueText,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
        if (subtitle != null)
          Text(
            subtitle!,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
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
        ? AppTheme.brandAccent
        : AppTheme.brandSecondary;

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
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const Spacer(),
                SegmentedButton<RrdChartSeries>(
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                  ),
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
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => widget.onTimeframeChanged(tf),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 185,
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
                                    colorScheme.outlineVariant.withAlpha(90),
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
                                  color: lineColor.withAlpha(42),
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
