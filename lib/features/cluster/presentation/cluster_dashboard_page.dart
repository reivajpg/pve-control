import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/metric_bar.dart';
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
              _ClusterSummaryCard(overview: overview),
              const SizedBox(height: 20),
              Text(
                'Nodos (${overview.onlineNodes}/${overview.nodes.length} en línea)',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 10),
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

class _ClusterSummaryCard extends StatelessWidget {
  final ClusterOverview overview;

  const _ClusterSummaryCard({required this.overview});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  overview.clusterName ?? 'Nodo Independiente',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const Spacer(),
                if (overview.quorate != null)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    avatar: Icon(
                      overview.quorate!
                          ? Icons.verified_rounded
                          : Icons.warning_amber_rounded,
                      size: 18,
                      color: overview.quorate!
                          ? AppTheme.statusOnline
                          : AppTheme.statusDanger,
                    ),
                    label: Text(overview.quorate! ? 'Quórum OK' : 'Sin quórum'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _CounterTile(
                    icon: Icons.desktop_windows_outlined,
                    label: 'VMs (QEMU)',
                    value: '${overview.runningVms} / ${overview.totalVms}',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _CounterTile(
                    icon: Icons.inventory_2_outlined,
                    label: 'Contenedores',
                    value:
                        '${overview.runningContainers} / ${overview.totalContainers}',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            MetricProgressBar(
              label: 'CPU media (${overview.totalCpus} hilos)',
              trailing: PveFormatters.percent(overview.averageCpu),
              ratio: overview.averageCpu,
            ),
            const SizedBox(height: 12),
            MetricProgressBar(
              label: 'Memoria RAM',
              trailing:
                  '${PveFormatters.bytes(overview.usedMem)} / ${PveFormatters.bytes(overview.totalMem)}',
              ratio: overview.memRatio,
            ),
            const SizedBox(height: 12),
            MetricProgressBar(
              label: 'Disco raíz',
              trailing:
                  '${PveFormatters.bytes(overview.usedDisk)} / ${PveFormatters.bytes(overview.totalDisk)}',
              ratio: overview.diskRatio,
            ),
          ],
        ),
      ),
    );
  }
}

class _CounterTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _CounterTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withAlpha(128),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.labelSmall),
                Text(
                  value,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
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
        borderRadius: BorderRadius.circular(16),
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
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: node.isOnline
                          ? AppTheme.statusOnline
                          : AppTheme.statusDanger,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    node.node,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const Spacer(),
                  Text(
                    node.isOnline
                        ? PveFormatters.uptime(node.uptime)
                        : 'Fuera de línea',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  if (node.isOnline) const Icon(Icons.chevron_right_rounded),
                ],
              ),
              if (node.isOnline) ...[
                const SizedBox(height: 12),
                MetricProgressBar(
                  label: 'CPU (${node.maxCpu} hilos)',
                  trailing: PveFormatters.percent(node.cpu),
                  ratio: node.cpu,
                ),
                const SizedBox(height: 8),
                MetricProgressBar(
                  label: 'RAM',
                  trailing:
                      '${PveFormatters.bytes(node.mem)} / ${PveFormatters.bytes(node.maxMem)}',
                  ratio: node.memRatio,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
