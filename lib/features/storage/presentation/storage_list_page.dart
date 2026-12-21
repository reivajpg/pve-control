import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/metric_bar.dart';
import '../models/storage_models.dart';
import '../providers/storage_providers.dart';
import 'storage_content_page.dart';

class StorageListPage extends ConsumerWidget {
  final String? filterNode;

  const StorageListPage({super.key, this.filterNode});

  IconData _iconForType(String type) {
    switch (type) {
      case 'zfspool':
        return Icons.layers_rounded;
      case 'lvm':
      case 'lvmthin':
        return Icons.storage_rounded;
      case 'pbs':
        return Icons.backup_rounded;
      case 'nfs':
      case 'cifs':
        return Icons.cloud_queue_rounded;
      case 'rbd':
      case 'cephfs':
        return Icons.hub_rounded;
      default:
        return Icons.folder_rounded;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storagesAsync = filterNode != null
        ? ref.watch(nodeStoragesProvider(filterNode!))
        : ref.watch(allStoragesProvider);

    return RefreshIndicator(
      onRefresh: () async {
        if (filterNode != null) {
          ref.invalidate(nodeStoragesProvider(filterNode!));
        } else {
          ref.invalidate(allStoragesProvider);
        }
      },
      child: storagesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Center(child: Text('Error al cargar almacenamientos: $err')),
          ],
        ),
        data: (storages) {
          if (storages.isEmpty) {
            return ListView(
              padding: const EdgeInsets.all(32),
              children: const [
                Center(child: Text('No se encontraron pools de almacenamiento.')),
              ],
            );
          }

          final grouped = <String, List<StorageSummary>>{};
          for (final s in storages) {
            grouped.putIfAbsent(s.node, () => []).add(s);
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: grouped.entries.map((entry) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionHeader(
                    title: 'Nodo ${entry.key}',
                    trailing: Text(
                      '${entry.value.length} pools',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                  ...entry.value.map(
                    (storage) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => StorageContentPage(
                                node: storage.node,
                                storage: storage.storage,
                                storageSummary: storage,
                              ),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(9),
                                      decoration: BoxDecoration(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary
                                            .withAlpha(28),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(
                                        _iconForType(storage.type),
                                        size: 20,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            storage.storage,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                          Text(
                                            '${storage.type.toUpperCase()}${storage.shared ? ' • Compartido' : ''}',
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
                                    StatusPill(
                                      label: storage.active
                                          ? 'Activo'
                                          : 'Inactivo',
                                      color: storage.active
                                          ? AppTheme.statusOnline
                                          : AppTheme.statusDanger,
                                    ),
                                    const SizedBox(width: 4),
                                    const Icon(Icons.chevron_right_rounded),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                MetricProgressBar(
                                  label:
                                      'Libre: ${PveFormatters.bytes(storage.avail)}',
                                  trailing:
                                      '${PveFormatters.bytes(storage.used)} / ${PveFormatters.bytes(storage.total)}',
                                  ratio: storage.usageRatio,
                                ),
                                if (storage.contentTypes.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: storage.contentTypes
                                        .map(
                                          (ct) => Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .surfaceContainerHighest,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              ct,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall,
                                            ),
                                          ),
                                        )
                                        .toList(),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              );
            }).toList(),
          );
        },
      ),
    );
  }
}
