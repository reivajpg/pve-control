import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/metric_bar.dart';
import '../../cluster/models/cluster_models.dart';
import '../../storage/models/storage_models.dart';
import '../../storage/presentation/storage_content_page.dart';
import '../../storage/providers/storage_providers.dart';
import '../../terminal/data/termproxy_service.dart';
import '../../terminal/presentation/terminal_page.dart';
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

  GuestVolumesQuery get _volumesQuery => (
        node: widget.initialGuest.node,
        vmid: widget.initialGuest.vmid,
      );

  void _refreshAll() {
    ref.invalidate(guestStatusProvider(_id));
    ref.invalidate(guestConfigProvider(_id));
    ref.invalidate(guestSnapshotsProvider(_id));
    ref.invalidate(guestVolumesProvider(_volumesQuery));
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

  void _openTerminal(GuestSummary guest) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TerminalPage(
          target: TerminalTarget.guest(
            node: guest.node,
            type: guest.type,
            vmid: guest.vmid,
            name: guest.name,
          ),
        ),
      ),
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

  Future<void> _showCreateBackupDialog() async {
    List<StorageSummary> storages;
    try {
      storages = await ref
          .read(storageRepositoryProvider)
          .getNodeStorages(_id.node);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudieron cargar almacenamientos: $e')),
      );
      return;
    }

    final backupPools =
        storages.where((s) => s.active && s.supportsBackups).toList();
    if (!mounted) return;
    if (backupPools.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No hay ningún almacenamiento activo con soporte de backups en este nodo.',
          ),
        ),
      );
      return;
    }

    var selectedStorage = backupPools.first.storage;
    var mode = 'snapshot';
    var compress = 'zstd';
    final notesCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Crear backup ahora (vzdump)'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: selectedStorage,
                  decoration:
                      const InputDecoration(labelText: 'Almacenamiento destino'),
                  items: backupPools
                      .map(
                        (s) => DropdownMenuItem(
                          value: s.storage,
                          child: Text(
                            '${s.storage} (libre ${PveFormatters.bytes(s.avail, decimals: 0)})',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => selectedStorage = v);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: mode,
                  decoration: const InputDecoration(labelText: 'Modo'),
                  items: const [
                    DropdownMenuItem(value: 'snapshot', child: Text('Snapshot')),
                    DropdownMenuItem(value: 'suspend', child: Text('Suspend')),
                    DropdownMenuItem(value: 'stop', child: Text('Stop')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => mode = v);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: compress,
                  decoration: const InputDecoration(labelText: 'Compresión'),
                  items: const [
                    DropdownMenuItem(value: 'zstd', child: Text('ZSTD (rápido)')),
                    DropdownMenuItem(value: 'gzip', child: Text('GZIP')),
                    DropdownMenuItem(value: 'lzo', child: Text('LZO')),
                    DropdownMenuItem(value: '0', child: Text('Sin compresión')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => compress = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nota (opcional)',
                    hintText: 'Ej. Backup manual móvil',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Iniciar backup'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;
    try {
      await ref.read(storageRepositoryProvider).runVzdumpBackup(
            node: _id.node,
            vmid: _id.vmid,
            storage: selectedStorage,
            mode: mode,
            compress: compress,
            notesTemplate: notesCtrl.text.trim(),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Backup iniciado en "$selectedStorage" ($mode).'),
        ),
      );
      ref.invalidate(guestVolumesProvider(_volumesQuery));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al iniciar backup: $e')),
      );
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
                  onChanged: (v) =>
                      setDialogState(() => includeRam = v ?? false),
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
    final coresCtrl =
        TextEditingController(text: (config.cores ?? 1).toString());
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

  Future<void> _showResizeDiskDialog(ParsedGuestDisk disk) async {
    final incCtrl = TextEditingController(text: '+5G');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Ampliar disco ${disk.key.toUpperCase()}'),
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
        SnackBar(
          content: Text(
            'Disco ${disk.key.toUpperCase()} ampliado (${incCtrl.text.trim()}).',
          ),
        ),
      );
      ref.invalidate(guestConfigProvider(_id));
      ref.invalidate(guestVolumesProvider(_volumesQuery));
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
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(guest.name),
              Text(
                '${guest.type.shortLabel} ${guest.vmid} • ${guest.node}',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
          actions: [
            if (guest.isRunning && !guest.isTemplate)
              IconButton(
                tooltip: 'Terminal',
                icon: const Icon(Icons.terminal_rounded),
                onPressed: () => _openTerminal(guest),
              ),
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _refreshAll,
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Resumen', icon: Icon(Icons.insights_rounded, size: 18)),
              Tab(text: 'Storage', icon: Icon(Icons.storage_rounded, size: 18)),
              Tab(text: 'Hardware', icon: Icon(Icons.memory_rounded, size: 18)),
              Tab(text: 'Snapshots', icon: Icon(Icons.history_rounded, size: 18)),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildSummaryTab(guest),
            _buildStorageTab(guest),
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

    final statusColor = guest.isRunning
        ? AppTheme.statusOnline
        : guest.isPaused
            ? AppTheme.statusWarning
            : AppTheme.statusStopped;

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
                    StatusPill(
                      label: guest.status.toUpperCase(),
                      color: statusColor,
                    ),
                    const Spacer(),
                    Text(
                      PveFormatters.uptime(guest.uptime),
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (guest.isRunning && !guest.isTemplate) ...[
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => _openTerminal(guest),
                      icon: const Icon(Icons.terminal_rounded),
                      label: Text(
                        guest.type == GuestType.lxc
                            ? 'Abrir Terminal (LXC Shell)'
                            : 'Abrir Terminal (QEMU Serial)',
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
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
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Expanded(
                      child: CircularMetricGauge(
                        label: 'CPU',
                        valueText: PveFormatters.percent(guest.cpu, decimals: 0),
                        subtitle: '${guest.maxCpu} vCPU',
                        ratio: guest.cpu,
                        color: AppTheme.brandAccent,
                      ),
                    ),
                    Expanded(
                      child: CircularMetricGauge(
                        label: 'RAM',
                        valueText:
                            PveFormatters.percent(guest.memRatio, decimals: 0),
                        subtitle: PveFormatters.bytes(guest.mem, decimals: 0),
                        ratio: guest.memRatio,
                        color: AppTheme.brandSecondary,
                      ),
                    ),
                    Expanded(
                      child: CircularMetricGauge(
                        label: 'Disco',
                        valueText:
                            PveFormatters.percent(guest.diskRatio, decimals: 0),
                        subtitle: PveFormatters.bytes(guest.maxDisk, decimals: 0),
                        ratio: guest.diskRatio,
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Column(
                      children: [
                        Text('Red entrada',
                            style: Theme.of(context).textTheme.labelSmall),
                        const SizedBox(height: 2),
                        Text(
                          PveFormatters.bytes(guest.netIn),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    Column(
                      children: [
                        Text('Red salida',
                            style: Theme.of(context).textTheme.labelSmall),
                        const SizedBox(height: 2),
                        Text(
                          PveFormatters.bytes(guest.netOut),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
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

  Widget _buildStorageTab(GuestSummary guest) {
    final configAsync = ref.watch(guestConfigProvider(_id));
    final volumesAsync = ref.watch(guestVolumesProvider(_volumesQuery));

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(guestConfigProvider(_id));
          ref.invalidate(guestVolumesProvider(_volumesQuery));
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const SectionHeader(title: 'Discos y puntos de montaje asignados'),
            configAsync.when(
              loading: () => const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
              error: (err, _) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('Error al leer discos: $err'),
                ),
              ),
              data: (config) {
                if (config.disks.isEmpty) {
                  return const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No hay discos configurados.'),
                    ),
                  );
                }
                final parsedDisks = config.disks
                    .map((d) => ParsedGuestDisk.parse(d.key, d.value))
                    .toList();

                return Column(
                  children: parsedDisks.map((disk) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary
                                          .withAlpha(26),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(
                                      disk.isCdrom
                                          ? Icons.album_rounded
                                          : Icons.storage_rounded,
                                      size: 18,
                                      color:
                                          Theme.of(context).colorScheme.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${disk.key.toUpperCase()}${disk.mountPoint != null ? ' → ${disk.mountPoint}' : ''}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        Text(
                                          disk.storageName != null
                                              ? 'Pool: ${disk.storageName} • ${disk.volumeRef}'
                                              : disk.volumeRef,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (disk.sizeLabel != null)
                                    Chip(
                                      label: Text(disk.sizeLabel!),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  if (disk.resizable)
                                    OutlinedButton.icon(
                                      onPressed: () =>
                                          _showResizeDiskDialog(disk),
                                      icon: const Icon(
                                        Icons.open_in_full_rounded,
                                        size: 16,
                                      ),
                                      label: const Text('Ampliar'),
                                    ),
                                  if (disk.storageName != null)
                                    FilledButton.tonalIcon(
                                      onPressed: () =>
                                          Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => StorageContentPage(
                                            node: _id.node,
                                            storage: disk.storageName!,
                                            initialVmidFilter: _id.vmid,
                                          ),
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.folder_open_rounded,
                                        size: 16,
                                      ),
                                      label: Text('Ver pool ${disk.storageName}'),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
            const SizedBox(height: 16),
            SectionHeader(
              title: 'Volúmenes y Backups en pools del nodo',
              trailing: TextButton.icon(
                onPressed: _showCreateBackupDialog,
                icon: const Icon(Icons.backup_rounded, size: 17),
                label: const Text('Backup'),
              ),
            ),
            volumesAsync.when(
              loading: () => const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
              error: (err, _) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('Error al explorar volúmenes: $err'),
                ),
              ),
              data: (volumes) {
                if (volumes.isEmpty) {
                  return const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'No se encontraron volúmenes o backups para este ID en los pools activos.',
                      ),
                    ),
                  );
                }
                return Column(
                  children: volumes.map((vol) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: (vol.isBackup
                                    ? AppTheme.brandSecondary
                                    : AppTheme.brandAccent)
                                .withAlpha(30),
                            child: Icon(
                              vol.isBackup
                                  ? Icons.backup_rounded
                                  : Icons.dns_rounded,
                              size: 19,
                              color: vol.isBackup
                                  ? AppTheme.brandSecondary
                                  : AppTheme.brandAccent,
                            ),
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  vol.shortName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13.5,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (vol.isProtected)
                                const Icon(
                                  Icons.shield_rounded,
                                  size: 16,
                                  color: AppTheme.statusWarning,
                                ),
                            ],
                          ),
                          subtitle: Text(
                            [
                              vol.storage,
                              PveFormatters.bytes(vol.size),
                              vol.isBackup ? 'Backup' : vol.content,
                              if (vol.ctime != null)
                                PveFormatters.timestamp(vol.ctime),
                            ].join(' • '),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => StorageContentPage(
                                node: _id.node,
                                storage: vol.storage,
                                initialVmidFilter: _id.vmid,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
            const SizedBox(height: 64),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showCreateBackupDialog,
        icon: const Icon(Icons.backup_rounded),
        label: const Text('Crear Backup'),
      ),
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
            const SectionHeader(title: 'Cómputo y opciones'),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.memory_rounded),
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
            const SizedBox(height: 16),
            if (config.networks.isNotEmpty) ...[
              const SectionHeader(title: 'Interfaces de red'),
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
              const SizedBox(height: 16),
            ],
            if (config.otherOptions.isNotEmpty) ...[
              const SectionHeader(title: 'Parámetros adicionales'),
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
