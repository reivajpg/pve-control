import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../models/guest_models.dart';
import '../providers/guest_providers.dart';
import 'guest_detail_page.dart';

class GuestsListPage extends ConsumerWidget {
  const GuestsListPage({super.key});

  Color _statusColor(GuestSummary guest) {
    if (guest.isRunning) return AppTheme.statusOnline;
    if (guest.isPaused) return AppTheme.statusWarning;
    return AppTheme.statusStopped;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final guestsAsync = ref.watch(filteredGuestsProvider);
    final filter = ref.watch(guestFilterProvider);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'Buscar por nombre, VMID, nodo o etiqueta...',
              prefixIcon: Icon(Icons.search),
              isDense: true,
            ),
            onChanged: (value) {
              ref.read(guestFilterProvider.notifier).state =
                  filter.copyWith(searchQuery: value);
            },
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              FilterChip(
                label: const Text('VMs'),
                selected: filter.typeFilter == GuestType.qemu,
                onSelected: (selected) {
                  ref.read(guestFilterProvider.notifier).state = filter.copyWith(
                    typeFilter: () => selected ? GuestType.qemu : null,
                  );
                },
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: const Text('LXC'),
                selected: filter.typeFilter == GuestType.lxc,
                onSelected: (selected) {
                  ref.read(guestFilterProvider.notifier).state = filter.copyWith(
                    typeFilter: () => selected ? GuestType.lxc : null,
                  );
                },
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: const Text('En ejecución'),
                selected: filter.statusFilter == 'running',
                onSelected: (selected) {
                  ref.read(guestFilterProvider.notifier).state = filter.copyWith(
                    statusFilter: () => selected ? 'running' : null,
                  );
                },
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: const Text('Detenidos'),
                selected: filter.statusFilter == 'stopped',
                onSelected: (selected) {
                  ref.read(guestFilterProvider.notifier).state = filter.copyWith(
                    statusFilter: () => selected ? 'stopped' : null,
                  );
                },
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: const Text('Ocultar plantillas'),
                selected: filter.hideTemplates,
                onSelected: (selected) {
                  ref.read(guestFilterProvider.notifier).state =
                      filter.copyWith(hideTemplates: selected);
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => ref.refresh(guestListProvider.future),
            child: guestsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Error: $err')),
              data: (guests) {
                if (guests.isEmpty) {
                  return ListView(
                    padding: const EdgeInsets.all(32),
                    children: const [
                      Center(
                        child: Text(
                          'No hay VMs o contenedores que coincidan con los filtros.',
                        ),
                      ),
                    ],
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: guests.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final guest = guests[index];
                    final statusColor = _statusColor(guest);

                    return Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        leading: Stack(
                          alignment: Alignment.bottomRight,
                          children: [
                            CircleAvatar(
                              child: Icon(
                                guest.type == GuestType.qemu
                                    ? Icons.desktop_windows_rounded
                                    : Icons.inventory_2_rounded,
                              ),
                            ),
                            Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: statusColor,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Theme.of(context).colorScheme.surface,
                                  width: 2,
                                ),
                              ),
                            ),
                          ],
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                guest.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .secondaryContainer,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${guest.type.shortLabel} ${guest.vmid}',
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ),
                          ],
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                guest.isRunning
                                    ? '${guest.node} • CPU ${PveFormatters.percent(guest.cpu)} • RAM ${PveFormatters.bytes(guest.mem)}/${PveFormatters.bytes(guest.maxMem)}'
                                    : '${guest.node} • ${guest.isTemplate ? 'Plantilla' : 'Detenido'}',
                              ),
                              if (guest.tags.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: guest.tags
                                      .map(
                                        (tag) => Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            color: Theme.of(context)
                                                .colorScheme
                                                .surfaceContainerHighest,
                                          ),
                                          child: Text(
                                            tag,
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
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => GuestDetailPage(initialGuest: guest),
                          ),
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
    );
  }
}
