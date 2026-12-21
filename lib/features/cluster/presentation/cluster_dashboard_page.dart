import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/metric_bar.dart';
import '../../terminal/data/termproxy_service.dart';
import '../../terminal/presentation/terminal_page.dart';
import '../models/cluster_models.dart';
import '../providers/cluster_providers.dart';
import 'node_detail_page.dart';

class ClusterDashboardPage extends ConsumerWidget {
  const ClusterDashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overviewAsync = ref.watch(clusterOverviewProvider);

    return RefreshIndicator(
      onRefresh: () => ref.refresh(clusterOverviewProvider.future),
      child: overviewAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Icon(
              Icons.error_outline,
              size: 48,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(
              'No se pudo obtener el estado del clúster',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(err.toString(), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            Center(
              child: FilledButton.icon(
                onPressed: () => ref.invalidate(clusterOverviewProvider),
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              ),
            ),
          ],
        ),
        data: (overview) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _ClusterHeroCard(overview: overview),
              const SizedBox(height: 20),
              SectionHeader(
                title: 'Nodos',
                trailing: Text(
                  '${overview.onlineNodes}/${overview.nodes.length} en línea',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppTheme.statusOnline,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              if (overview.nodes.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('No se encontraron nodos disponibles.'),
                  ),
                )
              else
                ...overview.nodes.map(
                  (node) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _NodeCard(node: node),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ClusterHeroCard extends StatelessWidget {
  final ClusterOverview overview;

  const _ClusterHeroCard({required this.overview});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    overview.clusterName ?? 'Nodo Independiente',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                  ),
                ),
                if (overview.quorate != null)
                  StatusPill(
                    label: overview.quorate! ? 'Quórum OK' : 'Sin quórum',
                    color: overview.quorate!
                        ? AppTheme.statusOnline
                        : AppTheme.statusDanger,
                    icon: overview.quorate!
                        ? Icons.verified_rounded
                        : Icons.warning_amber_rounded,
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Expanded(
                  child: CircularMetricGauge(
                    label: 'CPU',
                    valueText: PveFormatters.percent(overview.averageCpu, decimals: 0),
                    subtitle: '${overview.totalCpus} hilos',
                    ratio: overview.averageCpu,
                    color: AppTheme.brandAccent,
                  ),
                ),
                Expanded(
                  child: CircularMetricGauge(
                    label: 'RAM',
                    valueText: PveFormatters.percent(overview.memRatio, decimals: 0),
                    subtitle: PveFormatters.bytes(overview.usedMem, decimals: 0),
                    ratio: overview.memRatio,
                    color: AppTheme.brandSecondary,
                  ),
                ),
                Expanded(
                  child: CircularMetricGauge(
                    label: 'Disco',
                    valueText: PveFormatters.percent(overview.diskRatio, decimals: 0),
                    subtitle: PveFormatters.bytes(overview.usedDisk, decimals: 0),
                    ratio: overview.diskRatio,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: _CounterPill(
                    icon: Icons.desktop_windows_rounded,
                    label: 'VMs activas',
                    value: '${overview.runningVms} / ${overview.totalVms}',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _CounterPill(
                    icon: Icons.inventory_2_rounded,
                    label: 'LXC activos',
                    value:
                        '${overview.runningContainers} / ${overview.totalContainers}',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CounterPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _CounterPill({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withAlpha(115),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            size: 20,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
                Text(
                  value,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NodeCard extends StatelessWidget {
  final NodeSummary node;

  const _NodeCard({required this.node});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: node.isOnline
            ? () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => NodeDetailPage(nodeName: node.node),
                  ),
                )
            : null,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: (node.isOnline
                              ? AppTheme.statusOnline
                              : AppTheme.statusDanger)
                          .withAlpha(28),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.dns_rounded,
                      size: 20,
                      color: node.isOnline
                          ? AppTheme.statusOnline
                          : AppTheme.statusDanger,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          node.node,
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                        ),
                        Text(
                          node.isOnline
                              ? 'Activo • ${PveFormatters.uptime(node.uptime)}'
                              : 'Fuera de línea',
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
                  if (node.isOnline)
                    IconButton.filledTonal(
                      tooltip: 'Abrir terminal del nodo',
                      icon: const Icon(Icons.terminal_rounded, size: 19),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => TerminalPage(
                            target: TerminalTarget.node(node: node.node),
                          ),
                        ),
                      ),
                    ),
                  if (node.isOnline) const Icon(Icons.chevron_right_rounded),
                ],
              ),
              if (node.isOnline) ...[
                const SizedBox(height: 14),
                MetricProgressBar(
                  label: 'CPU (${node.maxCpu} hilos)',
                  trailing: PveFormatters.percent(node.cpu),
                  ratio: node.cpu,
                  compact: true,
                ),
                const SizedBox(height: 8),
                MetricProgressBar(
                  label: 'RAM',
                  trailing:
                      '${PveFormatters.bytes(node.mem)} / ${PveFormatters.bytes(node.maxMem)}',
                  ratio: node.memRatio,
                  compact: true,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
