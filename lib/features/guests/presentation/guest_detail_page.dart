import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/metric_bar.dart';
import '../../cluster/models/cluster_models.dart';
import '../models/guest_models.dart';
import '../providers/guest_providers.dart';

class GuestDetailPage extends ConsumerStatefulWidget {
  final GuestSummary initialGuest;

  const GuestDetailPage({super.key, required this.initialGuest});

  @override
  ConsumerState<GuestDetailPage> createState() => _GuestDetailPageState();
}

class _GuestDetailPageState extends ConsumerState<GuestDetailPage> {
  RrdTimeframe _timeframe = RrdTimeframe.hour;
  bool _actionBusy = false;

  GuestIdentity get _id => (
        node: widget.initialGuest.node,
        type: widget.initialGuest.type,
        vmid: widget.initialGuest.vmid,
      );

  void _refreshAll() {
    ref.invalidate(guestStatusProvider(_id));
    ref.invalidate(guestConfigProvider(_id));
    ref.invalidate(guestSnapshotsProvider(_id));
    ref.invalidate(guestListProvider);
    ref.invalidate(
      guestRrdDataProvider((
        node: _id.node,
        type: _id.type,
        vmid: _id.vmid,
        timeframe: _timeframe,
      )),
    );
  }

  Future<void> _runPowerAction(GuestPowerAction action) async {
    if (action.requiresConfirmation) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${action.label} ${widget.initialGuest.name}'),
          content: Text(
            '¿Seguro que deseas ejecutar "${action.label}" en '
            '${widget.initialGuest.type.shortLabel} ${widget.initialGuest.vmid}?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(action.label),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    setState(() => _actionBusy = true);
    try {
      final upid = await ref.read(guestRepositoryProvider).executePowerAction(
            node: _id.node,
            type: _id.type,
            vmid: _id.vmid,
            action: action,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Acción "${action.label}" enviada${upid.isNotEmpty ? ' (UPID recibido)' : ''}.',
          ),
        ),
      );
      await Future<void>.delayed(const Duration(seconds: 1));
      _refreshAll();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al ejecutar acción: $e')),
      );
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  Future<void> _showCreateSnapshotDialog() async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    var includeRam = false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Crear snapshot'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nombre del snapshot',
                  hintText: 'Ej. antes_actualizacion',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Descripción (opcional)',
                ),
              ),
              if (_id.type == GuestType.qemu) ...[
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Incluir memoria RAM (vmstate)'),
                  value: includeRam,
                  onChanged: (v) => setDialogState(() => includeRam = v ?? false),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Crear'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || nameCtrl.text.trim().isEmpty || !mounted) return;
    try {
      await ref.read(guestRepositoryProvider).createSnapshot(
            node: _id.node,
            type: _id.type,
            vmid: _id.vmid,
            snapname: nameCtrl.text.trim(),
            description: descCtrl.text.trim(),
            includeRam: includeRam,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Creando snapshot "${nameCtrl.text.trim()}"...')),
      );
      ref.invalidate(guestSnapshotsProvider(_id));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al crear snapshot: $e')),
      );
    }
  }

  Future<void> _showEditComputeDialog(GuestConfig config) async {
    final coresCtrl = TextEditingController(text: (config.cores ?? 1).toString());
    final memCtrl =
        TextEditingController(text: (config.memoryMb ?? 1024).toString());

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Editar CPU y Memoria'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: coresCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Núcleos (cores)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: memCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Memoria RAM (MiB)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Aplicar'),
          ),
        ],
      ),
    );

    if (saved != true || !mounted) return;
    final cores = int.tryParse(coresCtrl.text.trim());
    final mem = int.tryParse(memCtrl.text.trim());
    if (cores == null || cores < 1 || mem == null || mem < 64) return;

    try {
      await ref.read(guestRepositoryProvider).updateGuestConfig(
            node: _id.node,
            type: _id.type,
            vmid: _id.vmid,
            updates: {'cores': cores, 'memory': mem},
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Configuración de hardware actualizada.')),
      );
      ref.invalidate(guestConfigProvider(_id));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al actualizar configuración: $e')),
      );
    }
  }

  Future<void> _showResizeDiskDialog(GuestHardwareItem disk) async {
    final incCtrl = TextEditingController(text: '+5G');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Ampliar disco ${disk.label}'),
        content: TextField(
          controller: incCtrl,
          decoration: const InputDecoration(
            labelText: 'Incremento de tamaño',
            hintText: '+5G, +10G, +512M',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Ampliar'),
          ),
        ],
      ),
    );
    if (confirmed != true || incCtrl.text.trim().isEmpty || !mounted) return;
    try {
      await ref.read(guestRepositoryProvider).resizeGuestDisk(
            node: _id.node,
            type: _id.type,
            vmid: _id.vmid,
            disk: disk.key,
            sizeIncrement: incCtrl.text.trim(),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Disco ${disk.label} ampliado (${incCtrl.text.trim()}).')),
      );
      ref.invalidate(guestConfigProvider(_id));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al ampliar disco: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final statusAsync = ref.watch(guestStatusProvider(_id));
    final guest = statusAsync.valueOrNull ?? widget.initialGuest;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(guest.name),
              Text(
                '${guest.type.shortLabel} ${guest.vmid} • ${guest.node}',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: _refreshAll,
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Resumen', icon: Icon(Icons.insights_rounded)),
              Tab(text: 'Hardware', icon: Icon(Icons.memory_rounded)),
              Tab(text: 'Snapshots', icon: Icon(Icons.history_rounded)),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildSummaryTab(guest),
            _buildHardwareTab(),
            _buildSnapshotsTab(),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryTab(GuestSummary guest) {
    final rrdAsync = ref.watch(
      guestRrdDataProvider((
        node: _id.node,
        type: _id.type,
        vmid: _id.vmid,
        timeframe: _timeframe,
      )),
    );

    final availableActions = <GuestPowerAction>[
      if (guest.isStopped) GuestPowerAction.start,
      if (guest.isPaused && guest.type == GuestType.qemu)
        GuestPowerAction.resume,
      if (guest.isRunning) ...[
        GuestPowerAction.shutdown,
        GuestPowerAction.reboot,
        GuestPowerAction.stop,
        if (guest.type == GuestType.qemu) GuestPowerAction.reset,
        if (guest.type == GuestType.qemu) GuestPowerAction.suspend,
      ],
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.circle,
                      size: 12,
                      color: guest.isRunning
                          ? AppTheme.statusOnline
                          : guest.isPaused
                              ? AppTheme.statusWarning
                              : AppTheme.statusStopped,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      guest.status.toUpperCase(),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const Spacer(),
                    Text(PveFormatters.uptime(guest.uptime)),
                  ],
                ),
                const SizedBox(height: 14),
                if (guest.isTemplate)
                  const Text('Esta entrada es una plantilla (no iniciable).')
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: availableActions.map((action) {
                      final isStart = action == GuestPowerAction.start ||
                          action == GuestPowerAction.resume;
                      return isStart
                          ? FilledButton.icon(
                              onPressed: _actionBusy
                                  ? null
                                  : () => _runPowerAction(action),
                              icon: const Icon(Icons.play_arrow_rounded),
                              label: Text(action.label),
                            )
                          : OutlinedButton(
                              onPressed: _actionBusy
                                  ? null
                                  : () => _runPowerAction(action),
                              child: Text(action.label),
                            );
                    }).toList(),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                MetricProgressBar(
                  label: 'CPU (${guest.maxCpu} vCPU)',
                  trailing: PveFormatters.percent(guest.cpu),
                  ratio: guest.cpu,
                ),
                const SizedBox(height: 10),
                MetricProgressBar(
                  label: 'Memoria RAM',
                  trailing:
                      '${PveFormatters.bytes(guest.mem)} / ${PveFormatters.bytes(guest.maxMem)}',
                  ratio: guest.memRatio,
                ),
                const SizedBox(height: 10),
                MetricProgressBar(
                  label: 'Almacenamiento',
                  trailing:
                      '${PveFormatters.bytes(guest.disk)} / ${PveFormatters.bytes(guest.maxDisk)}',
                  ratio: guest.diskRatio,
                ),
                const Divider(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Column(
                      children: [
                        Text('Red entrada',
                            style: Theme.of(context).textTheme.labelSmall),
                        Text(PveFormatters.bytes(guest.netIn)),
                      ],
                    ),
                    Column(
                      children: [
                        Text('Red salida',
                            style: Theme.of(context).textTheme.labelSmall),
                        Text(PveFormatters.bytes(guest.netOut)),
                      ],
                    ),
                  ],
                ),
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
      ],
    );
  }

  Widget _buildHardwareTab() {
    final configAsync = ref.watch(guestConfigProvider(_id));
    return configAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error al cargar hardware: $err')),
      data: (config) {
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.memory),
                    title: const Text('Procesador y Memoria'),
                    subtitle: Text(
                      '${config.sockets ?? 1} socket(s), ${config.cores ?? 1} núcleo(s) • '
                      '${config.memoryMb ?? 0} MiB RAM'
                      '${config.swapMb != null ? ' • ${config.swapMb} MiB Swap' : ''}',
                    ),
                    trailing: IconButton(
                      tooltip: 'Editar CPU y RAM',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _showEditComputeDialog(config),
                    ),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    title: const Text('Iniciar al arrancar el nodo (onboot)'),
                    value: config.onBoot,
                    onChanged: (val) async {
                      await ref.read(guestRepositoryProvider).updateGuestConfig(
                            node: _id.node,
                            type: _id.type,
                            vmid: _id.vmid,
                            updates: {'onboot': val ? 1 : 0},
                          );
                      ref.invalidate(guestConfigProvider(_id));
                    },
                  ),
                  SwitchListTile(
                    title: const Text('Protección contra eliminación'),
                    value: config.protection,
                    onChanged: (val) async {
                      await ref.read(guestRepositoryProvider).updateGuestConfig(
                            node: _id.node,
                            type: _id.type,
                            vmid: _id.vmid,
                            updates: {'protection': val ? 1 : 0},
                          );
                      ref.invalidate(guestConfigProvider(_id));
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (config.disks.isNotEmpty) ...[
              Text(
                'Discos y volúmenes',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 6),
              Card(
                child: Column(
                  children: config.disks
                      .map(
                        (disk) => ListTile(
                          leading: const Icon(Icons.storage_rounded),
                          title: Text(disk.label),
                          subtitle: Text(disk.value),
                          trailing: disk.resizable
                              ? IconButton(
                                  tooltip: 'Ampliar disco',
                                  icon: const Icon(Icons.open_in_full_rounded),
                                  onPressed: () => _showResizeDiskDialog(disk),
                                )
                              : null,
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (config.networks.isNotEmpty) ...[
              Text(
                'Interfaces de red',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 6),
              Card(
                child: Column(
                  children: config.networks
                      .map(
                        (net) => ListTile(
                          leading: const Icon(Icons.settings_ethernet_rounded),
                          title: Text(net.label),
                          subtitle: Text(net.value),
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (config.otherOptions.isNotEmpty) ...[
              Text(
                'Otras opciones de configuración',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 6),
              Card(
                child: Column(
                  children: config.otherOptions
                      .map(
                        (opt) => ListTile(
                          dense: true,
                          title: Text(opt.label),
                          subtitle: Text(opt.value),
                        ),
                      )
                      .toList(),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildSnapshotsTab() {
    final snapsAsync = ref.watch(guestSnapshotsProvider(_id));
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(guestSnapshotsProvider(_id).future),
        child: snapsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) =>
              Center(child: Text('Error al cargar snapshots: $err')),
          data: (snapshots) {
            if (snapshots.isEmpty) {
              return ListView(
                padding: const EdgeInsets.all(32),
                children: const [
                  Center(
                    child: Text('No hay snapshots creados para este invitado.'),
                  ),
                ],
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: snapshots.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final snap = snapshots[index];
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.photo_camera_back_outlined),
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(
                            snap.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (snap.hasVmState)
                          const Chip(
                            label: Text('RAM'),
                            visualDensity: VisualDensity.compact,
                          ),
                      ],
                    ),
                    subtitle: Text(
                      '${PveFormatters.timestamp(snap.snaptime)}'
                      '${snap.description.isNotEmpty ? '\n${snap.description}' : ''}',
                    ),
                    trailing: PopupMenuButton<String>(
                      onSelected: (action) async {
                        if (action == 'rollback') {
                          final ok = await _confirmSnapAction(
                            'Restaurar snapshot',
                            '¿Seguro que deseas restaurar "${snap.name}"? Los cambios actuales se perderán.',
                          );
                          if (!ok) return;
                          await ref
                              .read(guestRepositoryProvider)
                              .rollbackSnapshot(
                                node: _id.node,
                                type: _id.type,
                                vmid: _id.vmid,
                                snapname: snap.name,
                              );
                        } else if (action == 'delete') {
                          final ok = await _confirmSnapAction(
                            'Eliminar snapshot',
                            '¿Deseas eliminar definitivamente "${snap.name}"?',
                          );
                          if (!ok) return;
                          await ref
                              .read(guestRepositoryProvider)
                              .deleteSnapshot(
                                node: _id.node,
                                type: _id.type,
                                vmid: _id.vmid,
                                snapname: snap.name,
                              );
                        }
                        if (mounted) {
                          ref.invalidate(guestSnapshotsProvider(_id));
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'rollback',
                          child: Text('Restaurar (Rollback)'),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text('Eliminar'),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showCreateSnapshotDialog,
        icon: const Icon(Icons.add_a_photo_outlined),
        label: const Text('Snapshot'),
      ),
    );
  }

  Future<bool> _confirmSnapAction(String title, String message) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    return result == true;
  }
}
