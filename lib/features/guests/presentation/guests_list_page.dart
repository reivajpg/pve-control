import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/metric_bar.dart';
import '../../terminal/data/termproxy_service.dart';
import '../../terminal/presentation/terminal_page.dart';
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
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'Buscar por nombre, VMID, nodo o etiqueta...',
              prefixIcon: Icon(Icons.search_rounded),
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
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Row(
            children: [
              FilterChip(
                label: const Text('VMs'),
                visualDensity: VisualDensity.compact,
                selected: filter.typeFilter == GuestType.qemu,
                onSelected: (selected) {
                  ref.read(guestFilterProvider.notifier).state = filter.copyWith(
                    typeFilter: () => selected ? GuestType.qemu : null,
                  );
                },
              ),
              const SizedBox(width: 6),
              FilterChip(
                label: const Text('LXC'),
                visualDensity: VisualDensity.compact,
                selected: filter.typeFilter == GuestType.lxc,
                onSelected: (selected) {
                  ref.read(guestFilterProvider.notifier).state = filter.copyWith(
                    typeFilter: () => selected ? GuestType.lxc : null,
                  );
                },
              ),
              const SizedBox(width: 6),
              FilterChip(
                label: const Text('Activos'),
                visualDensity: VisualDensity.compact,
                selected: filter.statusFilter == 'running',
                onSelected: (selected) {
                  ref.read(guestFilterProvider.notifier).state = filter.copyWith(
                    statusFilter: () => selected ? 'running' : null,
                  );
                },
              ),
              const SizedBox(width: 6),
              FilterChip(
                label: const Text('Detenidos'),
                visualDensity: VisualDensity.compact,
                selected: filter.statusFilter == 'stopped',
                onSelected: (selected) {
                  ref.read(guestFilterProvider.notifier).state = filter.copyWith(
                    statusFilter: () => selected ? 'stopped' : null,
                  );
                },
              ),
              const SizedBox(width: 6),
              FilterChip(
                label: const Text('Sin plantillas'),
                visualDensity: VisualDensity.compact,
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
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => GuestDetailPage(initialGuest: guest),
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
                                      color: statusColor.withAlpha(28),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(
                                      guest.type == GuestType.qemu
                                          ? Icons.desktop_windows_rounded
                                          : Icons.inventory_2_rounded,
                                      size: 20,
                                      color: statusColor,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                guest.name,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleSmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      fontSize: 15,
                                                    ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 7,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .surfaceContainerHighest,
                                                borderRadius:
                                                    BorderRadius.circular(7),
                                              ),
                                              child: Text(
                                                '${guest.type.shortLabel} ${guest.vmid}',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${guest.node} • ${guest.isTemplate ? 'Plantilla' : (guest.isRunning ? PveFormatters.uptime(guest.uptime) : guest.status)}',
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
                                  if (guest.isRunning && !guest.isTemplate)
                                    IconButton.filledTonal(
                                      tooltip: 'Abrir terminal',
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(
                                        Icons.terminal_rounded,
                                        size: 18,
                                      ),
                                      onPressed: () =>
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
                                      ),
                                    ),
                                  const Icon(Icons.chevron_right_rounded),
                                ],
                              ),
                              if (guest.isRunning) ...[
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: MetricProgressBar(
                                        label: 'CPU',
                                        trailing:
                                            PveFormatters.percent(guest.cpu),
                                        ratio: guest.cpu,
                                        compact: true,
                                        color: AppTheme.brandAccent,
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: MetricProgressBar(
                                        label: 'RAM',
                                        trailing: PveFormatters.bytes(
                                          guest.mem,
                                          decimals: 0,
                                        ),
                                        ratio: guest.memRatio,
                                        compact: true,
                                        color: AppTheme.brandSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              if (guest.tags.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: guest.tags
                                      .map(
                                        (tag) => Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary
                                                .withAlpha(24),
                                          ),
                                          child: Text(
                                            '#$tag',
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .primary,
                                                  fontWeight: FontWeight.w600,
                                                ),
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
