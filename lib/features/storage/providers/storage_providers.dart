import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../servers/providers/server_providers.dart';
import '../data/storage_repository.dart';
import '../models/storage_models.dart';

final storageRepositoryProvider = Provider<StorageRepository>((ref) {
  final client = ref.watch(activeClientProvider);
  if (client == null) {
    throw StateError('No hay una sesión activa con un servidor Proxmox VE.');
  }
  return StorageRepository(client);
});

final allStoragesProvider = FutureProvider<List<StorageSummary>>((ref) async {
  return ref.watch(storageRepositoryProvider).getAllStorages();
});

final nodeStoragesProvider =
    FutureProvider.family<List<StorageSummary>, String>((ref, node) async {
  return ref.watch(storageRepositoryProvider).getNodeStorages(node);
});

typedef StorageContentQuery = ({
  String node,
  String storage,
  String? content,
  int? vmid,
});

final storageContentProvider =
    FutureProvider.family<List<StorageContentItem>, StorageContentQuery>(
  (ref, query) async {
    return ref.watch(storageRepositoryProvider).getStorageContent(
          node: query.node,
          storage: query.storage,
          content: query.content,
          vmid: query.vmid,
        );
  },
);

typedef GuestVolumesQuery = ({String node, int vmid});

final guestVolumesProvider =
    FutureProvider.family<List<StorageContentItem>, GuestVolumesQuery>(
  (ref, query) async {
    return ref.watch(storageRepositoryProvider).getGuestVolumesAndBackups(
          node: query.node,
          vmid: query.vmid,
        );
  },
);
