import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/metric_bar.dart';
import '../models/storage_models.dart';
import '../providers/storage_providers.dart';

class StorageContentPage extends ConsumerStatefulWidget {
  final String node;
  final String storage;
  final StorageSummary? storageSummary;
  final int? initialVmidFilter;

  const StorageContentPage({
    super.key,
    required this.node,
    required this.storage,
    this.storageSummary,
    this.initialVmidFilter,
  });

  @override
  ConsumerState<StorageContentPage> createState() => _StorageContentPageState();
}

class _StorageContentPageState extends ConsumerState<StorageContentPage> {
  String? _contentFilter;
  int? _vmidFilter;

  @override
  void initState() {
    super.initState();
    _vmidFilter = widget.initialVmidFilter;
  }

  StorageContentQuery get _query => (
        node: widget.node,
        storage: widget.storage,
        content: _contentFilter,
        vmid: _vmidFilter,
      );

  IconData _iconForContent(String content) {
    switch (content) {
      case 'backup':
        return Icons.backup_rounded;
      case 'iso':
        return Icons.album_rounded;
      case 'vztmpl':
        return Icons.inventory_2_rounded;
      case 'images':
      case 'rootdir':
        return Icons.dns_rounded;
      default:
        return Icons.insert_drive_file_outlined;
    }
  }

  Future<void> _deleteItem(StorageContentItem item) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar volumen'),
        content: Text(
          '¿Seguro que deseas eliminar "${item.shortName}" (${PveFormatters.bytes(item.size)})?\n\n'
          'Esta acción es irreversible.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      await ref.read(storageRepositoryProvider).deleteVolume(
            node: widget.node,
            storage: widget.storage,
            volid: item.volid,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Volumen "${item.shortName}" eliminado.')),
      );
      ref.invalidate(storageContentProvider(_query));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo eliminar: $e')),
      );
    }
  }

  Future<void> _toggleProtection(StorageContentItem item) async {
    try {
      await ref.read(storageRepositoryProvider).setVolumeProtection(
            node: widget.node,
            storage: widget.storage,
            volid: item.volid,
            protected: !item.isProtected,
          );
      ref.invalidate(storageContentProvider(_query));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al cambiar protección: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final contentAsync = ref.watch(storageContentProvider(_query));
    const filterOptions = <String?, String>{
      null: 'Todos',
      'images': 'Discos VM',
      'rootdir': 'Volúmenes LXC',
      'backup': 'Backups',
      'iso': 'ISOs',
      'vztmpl': 'Plantillas',
    };

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.storage),
            Text(
              'Nodo ${widget.node}${_vmidFilter != null ? ' • VMID $_vmidFilter' : ''}',
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        ),
        actions: [
          if (_vmidFilter != null)
            TextButton(
              onPressed: () => setState(() => _vmidFilter = null),
              child: const Text('Ver todos'),
            ),
        ],
      ),
      body: Column(
        children: [
          if (widget.storageSummary != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: MetricProgressBar(
                    label:
                        '${widget.storageSummary!.type.toUpperCase()} • Libre ${PveFormatters.bytes(widget.storageSummary!.avail)}',
                    trailing:
                        '${PveFormatters.bytes(widget.storageSummary!.used)} / ${PveFormatters.bytes(widget.storageSummary!.total)}',
                    ratio: widget.storageSummary!.usageRatio,
                  ),
                ),
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: filterOptions.entries.map((entry) {
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(entry.value),
                    selected: _contentFilter == entry.key,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) =>
                        setState(() => _contentFilter = entry.key),
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.refresh(storageContentProvider(_query).future),
              child: contentAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) =>
                    Center(child: Text('Error al listar contenido: $err')),
                data: (items) {
                  if (items.isEmpty) {
                    return ListView(
                      padding: const EdgeInsets.all(32),
                      children: const [
                        Center(
                          child: Text(
                            'No hay volúmenes para el filtro seleccionado.',
                          ),
                        ),
                      ],
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .primary
                                .withAlpha(26),
                            child: Icon(
                              _iconForContent(item.content),
                              size: 20,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  item.shortName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (item.isProtected)
                                const Padding(
                                  padding: EdgeInsets.only(left: 6),
                                  child: Icon(
                                    Icons.shield_rounded,
                                    size: 16,
                                    color: AppTheme.statusWarning,
                                  ),
                                ),
                            ],
                          ),
                          subtitle: Text(
                            [
                              PveFormatters.bytes(item.size),
                              if (item.format.isNotEmpty)
                                item.format.toUpperCase(),
                              if (item.vmid != null) 'ID ${item.vmid}',
                              if (item.ctime != null)
                                PveFormatters.timestamp(item.ctime),
                              if (item.notes.isNotEmpty) item.notes,
                            ].join(' • '),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          trailing: PopupMenuButton<String>(
                            onSelected: (action) {
                              if (action == 'protect') {
                                _toggleProtection(item);
                              } else if (action == 'delete') {
                                _deleteItem(item);
                              }
                            },
                            itemBuilder: (_) => [
                              if (item.isBackup)
                                PopupMenuItem(
                                  value: 'protect',
                                  child: Text(
                                    item.isProtected
                                        ? 'Quitar protección'
                                        : 'Proteger backup',
                                  ),
                                ),
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text('Eliminar volumen'),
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
          ),
        ],
      ),
    );
  }
}
