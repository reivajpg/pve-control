import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../servers/providers/server_providers.dart';
import '../data/cluster_repository.dart';
import '../models/cluster_models.dart';

final clusterRepositoryProvider = Provider<ClusterRepository>((ref) {
  final client = ref.watch(activeClientProvider);
  if (client == null) {
    throw StateError('No hay una sesión activa con un servidor Proxmox VE.');
  }
  return ClusterRepository(client);
});

final clusterOverviewProvider = FutureProvider<ClusterOverview>((ref) async {
  final repo = ref.watch(clusterRepositoryProvider);
  return repo.getClusterOverview();
});

final nodeDetailedStatusProvider =
    FutureProvider.family<NodeDetailedStatus, String>((ref, node) async {
  final repo = ref.watch(clusterRepositoryProvider);
  return repo.getNodeStatus(node);
});

typedef NodeRrdRequest = ({String node, RrdTimeframe timeframe});

final nodeRrdDataProvider =
    FutureProvider.family<List<RrdDataPoint>, NodeRrdRequest>((ref, req) async {
  final repo = ref.watch(clusterRepositoryProvider);
  return repo.getNodeRrdData(req.node, timeframe: req.timeframe);
});
