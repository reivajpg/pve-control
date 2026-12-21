import '../../../core/network/pve_api_client.dart';
import '../../cluster/models/cluster_models.dart';
import '../models/guest_models.dart';

class GuestRepository {
  final PveApiClient _client;

  const GuestRepository(this._client);

  Future<List<GuestSummary>> getAllGuests() async {
    final data = await _client.get(
      '/cluster/resources',
      queryParameters: {'type': 'vm'},
    );
    if (data is! List) return const [];
    final guests = data
        .whereType<Map>()
        .map((item) => GuestSummary.fromJson(Map<String, dynamic>.from(item)))
        .toList();
    guests.sort((a, b) => a.vmid.compareTo(b.vmid));
    return guests;
  }

  Future<GuestSummary> getGuestStatus({
    required String node,
    required GuestType type,
    required int vmid,
  }) async {
    final data = await _client.get('/nodes/$node/${type.apiPath}/$vmid/status/current');
    final map = Map<String, dynamic>.from(data as Map);
    map['node'] = node;
    map['type'] = type.apiPath;
    map['vmid'] = vmid;
    return GuestSummary.fromJson(map);
  }

  Future<List<RrdDataPoint>> getGuestRrdData({
    required String node,
    required GuestType type,
    required int vmid,
    RrdTimeframe timeframe = RrdTimeframe.hour,
  }) async {
    final data = await _client.get(
      '/nodes/$node/${type.apiPath}/$vmid/rrddata',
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

  /// Executes a power action on a VM or LXC container and returns the Proxmox UPID.
  Future<String> executePowerAction({
    required String node,
    required GuestType type,
    required int vmid,
    required GuestPowerAction action,
  }) async {
    final data = await _client.post(
      '/nodes/$node/${type.apiPath}/$vmid/status/${action.apiAction}',
    );
    return (data ?? '').toString();
  }

  Future<GuestConfig> getGuestConfig({
    required String node,
    required GuestType type,
    required int vmid,
  }) async {
    final data = await _client.get('/nodes/$node/${type.apiPath}/$vmid/config');
    return GuestConfig.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<void> updateGuestConfig({
    required String node,
    required GuestType type,
    required int vmid,
    required Map<String, dynamic> updates,
  }) async {
    await _client.put(
      '/nodes/$node/${type.apiPath}/$vmid/config',
      data: updates,
    );
  }

  Future<void> resizeGuestDisk({
    required String node,
    required GuestType type,
    required int vmid,
    required String disk,
    required String sizeIncrement,
  }) async {
    await _client.put(
      '/nodes/$node/${type.apiPath}/$vmid/resize',
      data: {
        'disk': disk,
        'size': sizeIncrement,
      },
    );
  }

  Future<List<GuestSnapshot>> getSnapshots({
    required String node,
    required GuestType type,
    required int vmid,
  }) async {
    final data = await _client.get('/nodes/$node/${type.apiPath}/$vmid/snapshot');
    if (data is! List) return const [];
    final list = data
        .whereType<Map>()
        .map((item) => GuestSnapshot.fromJson(Map<String, dynamic>.from(item)))
        .where((s) => !s.isCurrentMarker)
        .toList();
    list.sort((a, b) => (b.snaptime ?? 0).compareTo(a.snaptime ?? 0));
    return list;
  }

  Future<String> createSnapshot({
    required String node,
    required GuestType type,
    required int vmid,
    required String snapname,
    String? description,
    bool includeRam = false,
  }) async {
    final payload = <String, dynamic>{
      'snapname': snapname.trim(),
      if (description != null && description.trim().isNotEmpty)
        'description': description.trim(),
      if (type == GuestType.qemu) 'vmstate': includeRam ? 1 : 0,
    };
    final data = await _client.post(
      '/nodes/$node/${type.apiPath}/$vmid/snapshot',
      data: payload,
    );
    return (data ?? '').toString();
  }

  Future<String> rollbackSnapshot({
    required String node,
    required GuestType type,
    required int vmid,
    required String snapname,
  }) async {
    final data = await _client.post(
      '/nodes/$node/${type.apiPath}/$vmid/snapshot/$snapname/rollback',
    );
    return (data ?? '').toString();
  }

  Future<String> deleteSnapshot({
    required String node,
    required GuestType type,
    required int vmid,
    required String snapname,
  }) async {
    final data = await _client.delete(
      '/nodes/$node/${type.apiPath}/$vmid/snapshot/$snapname',
    );
    return (data ?? '').toString();
  }

  Future<PveTaskStatus> getTaskStatus({
    required String node,
    required String upid,
  }) async {
    final encodedUpid = Uri.encodeComponent(upid);
    final data = await _client.get('/nodes/$node/tasks/$encodedUpid/status');
    return PveTaskStatus.fromJson(upid, Map<String, dynamic>.from(data as Map));
  }
}
