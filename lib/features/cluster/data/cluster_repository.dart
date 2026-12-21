import '../../../core/network/pve_api_client.dart';
import '../models/cluster_models.dart';

class ClusterRepository {
  final PveApiClient _client;

  const ClusterRepository(this._client);

  Future<PveVersionInfo> getVersion() async {
    final data = await _client.get('/version');
    return PveVersionInfo.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<List<ClusterStatusEntry>> getClusterStatus() async {
    try {
      final data = await _client.get('/cluster/status');
      if (data is! List) return const [];
      return data
          .whereType<Map>()
          .map((item) => ClusterStatusEntry.fromJson(Map<String, dynamic>.from(item)))
          .toList(growable: false);
    } catch (_) {
      // Standalone nodes or restricted API tokens may not have /cluster/status
      return const [];
    }
  }

  Future<List<NodeSummary>> getNodes() async {
    final data = await _client.get('/nodes');
    if (data is! List) return const [];
    final nodes = data
        .whereType<Map>()
        .map((item) => NodeSummary.fromJson(Map<String, dynamic>.from(item)))
        .toList();
    nodes.sort((a, b) => a.node.compareTo(b.node));
    return nodes;
  }

  Future<ClusterOverview> getClusterOverview() async {
    final results = await Future.wait([
      getClusterStatus(),
      getNodes(),
      _client.get('/cluster/resources', queryParameters: {'type': 'vm'}),
    ]);

    final statusEntries = results[0] as List<ClusterStatusEntry>;
    final nodes = results[1] as List<NodeSummary>;
    final rawGuests = results[2] is List ? results[2] as List : const [];

    ClusterStatusEntry? clusterMeta;
    for (final entry in statusEntries) {
      if (entry.type == 'cluster') {
        clusterMeta = entry;
        break;
      }
    }

    var totalVms = 0;
    var runningVms = 0;
    var totalContainers = 0;
    var runningContainers = 0;

    for (final item in rawGuests.whereType<Map>()) {
      final isTemplate = item['template'] == 1 || item['template'] == true;
      if (isTemplate) continue;
      final type = (item['type'] ?? '').toString();
      final isRunning = item['status'] == 'running';
      if (type == 'qemu') {
        totalVms++;
        if (isRunning) runningVms++;
      } else if (type == 'lxc') {
        totalContainers++;
        if (isRunning) runningContainers++;
      }
    }

    return ClusterOverview(
      clusterName: clusterMeta?.name,
      quorate: clusterMeta?.quorate,
      nodes: nodes,
      totalVms: totalVms,
      runningVms: runningVms,
      totalContainers: totalContainers,
      runningContainers: runningContainers,
    );
  }

  Future<NodeDetailedStatus> getNodeStatus(String node) async {
    final data = await _client.get('/nodes/$node/status');
    return NodeDetailedStatus.fromJson(
      node,
      Map<String, dynamic>.from(data as Map),
    );
  }

  Future<List<RrdDataPoint>> getNodeRrdData(
    String node, {
    RrdTimeframe timeframe = RrdTimeframe.hour,
  }) async {
    final data = await _client.get(
      '/nodes/$node/rrddata',
      queryParameters: {
        'timeframe': timeframe.apiValue,
        'cf': 'AVERAGE',
      },
    );
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((item) => RrdDataPoint.fromJson(Map<String, dynamic>.from(item)))
        .where((point) => point.time > 0)
        .toList(growable: false);
  }

  Future<void> sendNodePowerCommand(String node, String command) async {
    assert(command == 'reboot' || command == 'shutdown');
    await _client.post('/nodes/$node/status', data: {'command': command});
  }
}
