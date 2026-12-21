import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../cluster/models/cluster_models.dart';
import '../../servers/providers/server_providers.dart';
import '../data/guest_repository.dart';
import '../models/guest_models.dart';

final guestRepositoryProvider = Provider<GuestRepository>((ref) {
  final client = ref.watch(activeClientProvider);
  if (client == null) {
    throw StateError('No hay una sesión activa con un servidor Proxmox VE.');
  }
  return GuestRepository(client);
});

final guestListProvider = FutureProvider<List<GuestSummary>>((ref) async {
  final repo = ref.watch(guestRepositoryProvider);
  return repo.getAllGuests();
});

class GuestFilterState {
  final String searchQuery;
  final GuestType? typeFilter;
  final String? statusFilter; // null = all, 'running', 'stopped'
  final String? nodeFilter;
  final bool hideTemplates;

  const GuestFilterState({
    this.searchQuery = '',
    this.typeFilter,
    this.statusFilter,
    this.nodeFilter,
    this.hideTemplates = false,
  });

  GuestFilterState copyWith({
    String? searchQuery,
    GuestType? Function()? typeFilter,
    String? Function()? statusFilter,
    String? Function()? nodeFilter,
    bool? hideTemplates,
  }) {
    return GuestFilterState(
      searchQuery: searchQuery ?? this.searchQuery,
      typeFilter: typeFilter != null ? typeFilter() : this.typeFilter,
      statusFilter: statusFilter != null ? statusFilter() : this.statusFilter,
      nodeFilter: nodeFilter != null ? nodeFilter() : this.nodeFilter,
      hideTemplates: hideTemplates ?? this.hideTemplates,
    );
  }
}

final guestFilterProvider = StateProvider<GuestFilterState>(
  (ref) => const GuestFilterState(),
);

final filteredGuestsProvider = Provider<AsyncValue<List<GuestSummary>>>((ref) {
  final guestsAsync = ref.watch(guestListProvider);
  final filter = ref.watch(guestFilterProvider);

  return guestsAsync.whenData((guests) {
    final query = filter.searchQuery.trim().toLowerCase();
    return guests.where((guest) {
      if (filter.hideTemplates && guest.isTemplate) return false;
      if (filter.typeFilter != null && guest.type != filter.typeFilter) {
        return false;
      }
      if (filter.statusFilter != null && guest.status != filter.statusFilter) {
        return false;
      }
      if (filter.nodeFilter != null && guest.node != filter.nodeFilter) {
        return false;
      }
      if (query.isNotEmpty) {
        final matchName = guest.name.toLowerCase().contains(query);
        final matchId = guest.vmid.toString().contains(query);
        final matchNode = guest.node.toLowerCase().contains(query);
        final matchTag =
            guest.tags.any((tag) => tag.toLowerCase().contains(query));
        if (!matchName && !matchId && !matchNode && !matchTag) return false;
      }
      return true;
    }).toList(growable: false);
  });
});

typedef GuestIdentity = ({String node, GuestType type, int vmid});
typedef GuestRrdRequest = ({
  String node,
  GuestType type,
  int vmid,
  RrdTimeframe timeframe
});

final guestStatusProvider =
    FutureProvider.family<GuestSummary, GuestIdentity>((ref, id) async {
  final repo = ref.watch(guestRepositoryProvider);
  return repo.getGuestStatus(node: id.node, type: id.type, vmid: id.vmid);
});

final guestConfigProvider =
    FutureProvider.family<GuestConfig, GuestIdentity>((ref, id) async {
  final repo = ref.watch(guestRepositoryProvider);
  return repo.getGuestConfig(node: id.node, type: id.type, vmid: id.vmid);
});

final guestSnapshotsProvider =
    FutureProvider.family<List<GuestSnapshot>, GuestIdentity>((ref, id) async {
  final repo = ref.watch(guestRepositoryProvider);
  return repo.getSnapshots(node: id.node, type: id.type, vmid: id.vmid);
});

final guestRrdDataProvider =
    FutureProvider.family<List<RrdDataPoint>, GuestRrdRequest>((ref, req) async {
  final repo = ref.watch(guestRepositoryProvider);
  return repo.getGuestRrdData(
    node: req.node,
    type: req.type,
    vmid: req.vmid,
    timeframe: req.timeframe,
  );
});
