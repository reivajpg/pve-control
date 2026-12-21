import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/metric_bar.dart';
import '../../storage/presentation/storage_list_page.dart';
import '../../terminal/data/termproxy_service.dart';
import '../../terminal/presentation/terminal_page.dart';
import '../models/cluster_models.dart';
import '../providers/cluster_providers.dart';

class NodeDetailPage extends ConsumerStatefulWidget {
  final String nodeName;

  const NodeDetailPage({super.key, required this.nodeName});

  @override
  ConsumerState<NodeDetailPage> createState() => _NodeDetailPageState();
}

class _NodeDetailPageState extends ConsumerState<NodeDetailPage> {
  RrdTimeframe _timeframe = RrdTimeframe.hour;

  Future<void> _confirmPowerCommand(String command) async {
    final label = command == 'reboot' ? 'reiniciar' : 'apagar';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Confirmar acción en ${widget.nodeName}'),
        content: Text(
          '¿Seguro que deseas $label el nodo físico "${widget.nodeName}"? '
          'Todas las VMs y contenedores alojados en este nodo se verán afectados.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(command == 'reboot' ? 'Reiniciar' : 'Apagar'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    try {
      await ref
          .read(clusterRepositoryProvider)
          .sendNodePowerCommand(widget.nodeName, command);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text('Comando "$command" enviado al nodo ${widget.nodeName}.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al enviar comando: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final statusAsync = ref.watch(nodeDetailedStatusProvider(widget.nodeName));
    final rrdAsync = ref.watch(
      nodeRrdDataProvider((node: widget.nodeName, timeframe: _timeframe)),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text('Nodo ${widget.nodeName}'),
        actions: [
          IconButton(
            tooltip: 'Terminal',
            icon: const Icon(Icons.terminal_rounded),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => TerminalPage(
                  target: TerminalTarget.node(node: widget.nodeName),
                ),
              ),
            ),
          ),
          PopupMenuButton<String>(
            onSelected: _confirmPowerCommand,
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'reboot',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.restart_alt),
                  title: Text('Reiniciar nodo'),
                ),
              ),
              PopupMenuItem(
                value: 'shutdown',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.power_settings_new),
                  title: Text('Apagar nodo'),
                ),
              ),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(nodeDetailedStatusProvider(widget.nodeName));
          ref.invalidate(
            nodeRrdDataProvider((node: widget.nodeName, timeframe: _timeframe)),
          );
        },
        child: statusAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(child: Text('Error: $err')),
          data: (status) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => TerminalPage(
                            target: TerminalTarget.node(node: widget.nodeName),
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.terminal_rounded),
                      label: const Text('Consola Shell'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => Scaffold(
                            appBar: AppBar(
                              title: Text('Storage • ${widget.nodeName}'),
                            ),
                            body: StorageListPage(filterNode: widget.nodeName),
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.storage_rounded),
                      label: const Text('Almacenamiento'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          Expanded(
                            child: CircularMetricGauge(
                              label: 'CPU',
                              valueText: PveFormatters.percent(
                                status.cpuUsage,
                                decimals: 0,
                              ),
                              subtitle: '${status.cpuThreads} hilos',
                              ratio: status.cpuUsage,
                              color: AppTheme.brandAccent,
                            ),
                          ),
                          Expanded(
                            child: CircularMetricGauge(
                              label: 'RAM',
                              valueText: PveFormatters.percent(
                                status.memRatio,
                                decimals: 0,
                              ),
                              subtitle: PveFormatters.bytes(
                                status.memUsed,
                                decimals: 0,
                              ),
                              ratio: status.memRatio,
                              color: AppTheme.brandSecondary,
                            ),
                          ),
                          Expanded(
                            child: CircularMetricGauge(
                              label: 'Raíz /',
                              valueText: PveFormatters.percent(
                                status.rootfsRatio,
                                decimals: 0,
                              ),
                              subtitle: PveFormatters.bytes(
                                status.rootfsUsed,
                                decimals: 0,
                              ),
                              ratio: status.rootfsRatio,
                            ),
                          ),
                        ],
                      ),
                      if (status.swapTotal > 0) ...[
                        const SizedBox(height: 16),
                        MetricProgressBar(
                          label: 'Swap',
                          trailing:
                              '${PveFormatters.bytes(status.swapUsed)} / ${PveFormatters.bytes(status.swapTotal)}',
                          ratio: status.swapRatio,
                          compact: true,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              RrdMetricsChartCard(
                points: rrdAsync.valueOrNull ?? const [],
                timeframe: _timeframe,
                isLoading: rrdAsync.isLoading,
                onTimeframeChanged: (tf) => setState(() => _timeframe = tf),
              ),
              const SizedBox(height: 16),
              const SectionHeader(title: 'Información del sistema'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      _InfoRow('CPU', status.cpuModel),
                      _InfoRow(
                        'Topología',
                        '${status.cpuSockets} socket(s) × ${status.cpuCores} núcleos (${status.cpuThreads} hilos)',
                      ),
                      _InfoRow('Uptime', PveFormatters.uptime(status.uptime)),
                      _InfoRow(
                        'Load Average',
                        status.loadAvg
                            .map((e) => e.toStringAsFixed(2))
                            .join(', '),
                      ),
                      _InfoRow('Proxmox VE', status.pveVersion),
                      _InfoRow('Kernel', status.kernelVersion),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 108,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}
