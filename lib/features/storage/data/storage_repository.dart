import '../../../core/network/pve_api_client.dart';
import '../models/storage_models.dart';

class StorageRepository {
  final PveApiClient _client;

  const StorageRepository(this._client);

  Future<List<StorageSummary>> getAllStorages() async {
    final data = await _client.get(
      '/cluster/resources',
      queryParameters: {'type': 'storage'},
    );
    if (data is! List) return const [];
    final items = data
        .whereType<Map>()
        .map((e) =>
            StorageSummary.fromClusterResourceJson(Map<String, dynamic>.from(e)))
        .toList();
    items.sort((a, b) {
      final nodeCmp = a.node.compareTo(b.node);
      return nodeCmp != 0 ? nodeCmp : a.storage.compareTo(b.storage);
    });
    return items;
  }

  Future<List<StorageSummary>> getNodeStorages(String node) async {
    final data = await _client.get('/nodes/$node/storage');
    if (data is! List) return const [];
    final items = data
        .whereType<Map>()
        .map((e) =>
            StorageSummary.fromNodeStorageJson(node, Map<String, dynamic>.from(e)))
        .toList();
    items.sort((a, b) => a.storage.compareTo(b.storage));
    return items;
  }

  Future<List<StorageContentItem>> getStorageContent({
    required String node,
    required String storage,
    String? content,
    int? vmid,
  }) async {
    final params = <String, dynamic>{
      if (content != null && content.isNotEmpty) 'content': content,
      if (vmid != null) 'vmid': vmid,
    };
    final data = await _client.get(
      '/nodes/$node/storage/$storage/content',
      queryParameters: params.isEmpty ? null : params,
    );
    if (data is! List) return const [];
    final items = data
        .whereType<Map>()
        .map((e) => StorageContentItem.fromJson(
              node,
              storage,
              Map<String, dynamic>.from(e),
            ))
        .toList();
    items.sort((a, b) => (b.ctime ?? 0).compareTo(a.ctime ?? 0));
    return items;
  }

  /// Fetches all disks and backups belonging to [vmid] across every active
  /// storage pool on [node].
  Future<List<StorageContentItem>> getGuestVolumesAndBackups({
    required String node,
    required int vmid,
  }) async {
    final storages = await getNodeStorages(node);
    final relevant = storages.where(
      (s) => s.active && (s.supportsGuestVolumes || s.supportsBackups),
    );

    final futures = relevant.map((s) async {
      try {
        return await getStorageContent(
          node: node,
          storage: s.storage,
          vmid: vmid,
        );
      } catch (_) {
        return const <StorageContentItem>[];
      }
    });

    final results = await Future.wait(futures);
    final merged = results.expand((list) => list).toList();
    merged.sort((a, b) => (b.ctime ?? 0).compareTo(a.ctime ?? 0));
    return merged;
  }

  Future<String> deleteVolume({
    required String node,
    required String storage,
    required String volid,
  }) async {
    final encoded = Uri.encodeComponent(volid);
    final data = await _client.delete(
      '/nodes/$node/storage/$storage/content/$encoded',
    );
    return (data ?? '').toString();
  }

  Future<void> setVolumeProtection({
    required String node,
    required String storage,
    required String volid,
    required bool protected,
  }) async {
    final encoded = Uri.encodeComponent(volid);
    await _client.put(
      '/nodes/$node/storage/$storage/content/$encoded',
      data: {'protected': protected ? 1 : 0},
    );
  }

  Future<String> runVzdumpBackup({
    required String node,
    required int vmid,
    required String storage,
    String mode = 'snapshot',
    String compress = 'zstd',
    String? notesTemplate,
  }) async {
    final payload = <String, dynamic>{
      'vmid': vmid,
      'storage': storage,
      'mode': mode,
      'compress': compress,
      if (notesTemplate != null && notesTemplate.trim().isNotEmpty)
        'notes-template': notesTemplate.trim(),
    };
    final data = await _client.post('/nodes/$node/vzdump', data: payload);
    return (data ?? '').toString();
  }
}
