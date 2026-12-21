class StorageSummary {
  final String node;
  final String storage;
  final String type;
  final List<String> contentTypes;
  final int used;
  final int total;
  final int avail;
  final bool active;
  final bool shared;
  final bool enabled;

  const StorageSummary({
    required this.node,
    required this.storage,
    required this.type,
    required this.contentTypes,
    required this.used,
    required this.total,
    required this.avail,
    required this.active,
    required this.shared,
    required this.enabled,
  });

  double get usageRatio => total > 0 ? (used / total).clamp(0.0, 1.0) : 0.0;
  bool get supportsBackups => contentTypes.contains('backup');
  bool get supportsGuestVolumes =>
      contentTypes.contains('images') || contentTypes.contains('rootdir');

  factory StorageSummary.fromNodeStorageJson(
    String node,
    Map<String, dynamic> json,
  ) {
    final rawContent = (json['content'] ?? '').toString();
    final contentList = rawContent
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);

    return StorageSummary(
      node: node,
      storage: (json['storage'] ?? '').toString(),
      type: (json['type'] ?? 'dir').toString(),
      contentTypes: contentList,
      used: (json['used'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num?)?.toInt() ?? 0,
      avail: (json['avail'] as num?)?.toInt() ?? 0,
      active: json['active'] == 1 || json['active'] == true,
      shared: json['shared'] == 1 || json['shared'] == true,
      enabled: json['enabled'] == null ||
          json['enabled'] == 1 ||
          json['enabled'] == true,
    );
  }

  factory StorageSummary.fromClusterResourceJson(Map<String, dynamic> json) {
    final rawContent = (json['content'] ?? '').toString();
    final contentList = rawContent
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
    final used = (json['disk'] as num?)?.toInt() ?? 0;
    final total = (json['maxdisk'] as num?)?.toInt() ?? 0;

    return StorageSummary(
      node: (json['node'] ?? '').toString(),
      storage: (json['storage'] ?? '').toString(),
      type: (json['plugintype'] ?? 'storage').toString(),
      contentTypes: contentList,
      used: used,
      total: total,
      avail: total > used ? total - used : 0,
      active: (json['status'] ?? '') == 'available',
      shared: json['shared'] == 1 || json['shared'] == true,
      enabled: true,
    );
  }
}

class StorageContentItem {
  final String node;
  final String storage;
  final String volid;
  final String content; // 'images', 'rootdir', 'backup', 'iso', 'vztmpl', 'snippets'
  final String format;
  final int size;
  final int? vmid;
  final int? ctime;
  final String notes;
  final bool isProtected;

  const StorageContentItem({
    required this.node,
    required this.storage,
    required this.volid,
    required this.content,
    required this.format,
    required this.size,
    this.vmid,
    this.ctime,
    this.notes = '',
    this.isProtected = false,
  });

  String get shortName {
    final colonIdx = volid.indexOf(':');
    final afterPool = colonIdx >= 0 ? volid.substring(colonIdx + 1) : volid;
    final slashIdx = afterPool.lastIndexOf('/');
    return slashIdx >= 0 ? afterPool.substring(slashIdx + 1) : afterPool;
  }

  bool get isBackup => content == 'backup';
  bool get isGuestDisk => content == 'images' || content == 'rootdir';

  factory StorageContentItem.fromJson(
    String node,
    String storage,
    Map<String, dynamic> json,
  ) {
    return StorageContentItem(
      node: node,
      storage: storage,
      volid: (json['volid'] ?? '').toString(),
      content: (json['content'] ?? '').toString(),
      format: (json['format'] ?? '').toString(),
      size: (json['size'] as num?)?.toInt() ?? 0,
      vmid: (json['vmid'] as num?)?.toInt(),
      ctime: (json['ctime'] as num?)?.toInt(),
      notes: (json['notes'] ?? '').toString(),
      isProtected: json['protected'] == 1 || json['protected'] == true,
    );
  }
}

class ParsedGuestDisk {
  final String key;
  final String? storageName;
  final String volumeRef;
  final String? sizeLabel;
  final String? mountPoint;
  final bool isCdrom;
  final bool resizable;
  final Map<String, String> options;
  final String rawValue;

  const ParsedGuestDisk({
    required this.key,
    required this.storageName,
    required this.volumeRef,
    this.sizeLabel,
    this.mountPoint,
    required this.isCdrom,
    required this.resizable,
    required this.options,
    required this.rawValue,
  });

  factory ParsedGuestDisk.parse(String key, String rawValue) {
    final parts = rawValue.split(',').map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
    final first = parts.isNotEmpty ? parts.first : rawValue;

    String? storageName;
    String volumeRef = first;
    if (first.contains(':') && !first.startsWith('/')) {
      final idx = first.indexOf(':');
      storageName = first.substring(0, idx);
      volumeRef = first.substring(idx + 1);
    }

    final opts = <String, String>{};
    for (var i = 1; i < parts.length; i++) {
      final eq = parts[i].indexOf('=');
      if (eq > 0) {
        opts[parts[i].substring(0, eq)] = parts[i].substring(eq + 1);
      } else {
        opts[parts[i]] = 'true';
      }
    }

    final isCdrom = opts['media'] == 'cdrom' || first == 'none';
    final resizable = !isCdrom &&
        !key.startsWith('efidisk') &&
        !key.startsWith('tpmstate') &&
        storageName != null;

    return ParsedGuestDisk(
      key: key,
      storageName: storageName,
      volumeRef: volumeRef,
      sizeLabel: opts['size'],
      mountPoint: opts['mp'],
      isCdrom: isCdrom,
      resizable: resizable,
      options: opts,
      rawValue: rawValue,
    );
  }
}
