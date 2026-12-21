enum GuestType {
  qemu('qemu', 'VM'),
  lxc('lxc', 'LXC');

  final String apiPath;
  final String shortLabel;

  const GuestType(this.apiPath, this.shortLabel);

  static GuestType fromString(String value) {
    return value == 'lxc' ? GuestType.lxc : GuestType.qemu;
  }
}

enum GuestPowerAction {
  start('start', 'Iniciar', false),
  shutdown('shutdown', 'Apagar (ACPI)', true),
  reboot('reboot', 'Reiniciar', true),
  stop('stop', 'Forzar apagado', true),
  reset('reset', 'Resetear', true),
  suspend('suspend', 'Suspender', true),
  resume('resume', 'Reanudar', false);

  final String apiAction;
  final String label;
  final bool requiresConfirmation;

  const GuestPowerAction(this.apiAction, this.label, this.requiresConfirmation);
}

class GuestSummary {
  final int vmid;
  final String name;
  final String node;
  final GuestType type;
  final String status; // 'running', 'stopped', 'paused'
  final bool isTemplate;
  final double cpu;
  final int maxCpu;
  final int mem;
  final int maxMem;
  final int disk;
  final int maxDisk;
  final int uptime;
  final int netIn;
  final int netOut;
  final List<String> tags;

  const GuestSummary({
    required this.vmid,
    required this.name,
    required this.node,
    required this.type,
    required this.status,
    required this.isTemplate,
    required this.cpu,
    required this.maxCpu,
    required this.mem,
    required this.maxMem,
    required this.disk,
    required this.maxDisk,
    required this.uptime,
    required this.netIn,
    required this.netOut,
    required this.tags,
  });

  bool get isRunning => status == 'running';
  bool get isStopped => status == 'stopped';
  bool get isPaused => status == 'paused';
  double get memRatio => maxMem > 0 ? mem / maxMem : 0.0;
  double get diskRatio => maxDisk > 0 ? disk / maxDisk : 0.0;

  factory GuestSummary.fromJson(Map<String, dynamic> json) {
    final rawTags = (json['tags'] ?? '').toString();
    final parsedTags = rawTags
        .split(RegExp(r'[;,]'))
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList(growable: false);

    return GuestSummary(
      vmid: (json['vmid'] as num?)?.toInt() ?? 0,
      name: (json['name'] ?? 'Guest ${json['vmid'] ?? ''}').toString(),
      node: (json['node'] ?? '').toString(),
      type: GuestType.fromString((json['type'] ?? 'qemu').toString()),
      status: (json['status'] ?? 'stopped').toString(),
      isTemplate: json['template'] == 1 || json['template'] == true,
      cpu: (json['cpu'] as num?)?.toDouble() ?? 0.0,
      maxCpu: (json['maxcpu'] as num?)?.toInt() ?? 1,
      mem: (json['mem'] as num?)?.toInt() ?? 0,
      maxMem: (json['maxmem'] as num?)?.toInt() ?? 0,
      disk: (json['disk'] as num?)?.toInt() ?? 0,
      maxDisk: (json['maxdisk'] as num?)?.toInt() ?? 0,
      uptime: (json['uptime'] as num?)?.toInt() ?? 0,
      netIn: (json['netin'] as num?)?.toInt() ?? 0,
      netOut: (json['netout'] as num?)?.toInt() ?? 0,
      tags: parsedTags,
    );
  }
}

class GuestSnapshot {
  final String name;
  final String description;
  final int? snaptime;
  final bool hasVmState;
  final String? parent;

  const GuestSnapshot({
    required this.name,
    required this.description,
    this.snaptime,
    required this.hasVmState,
    this.parent,
  });

  bool get isCurrentMarker => name == 'current';

  factory GuestSnapshot.fromJson(Map<String, dynamic> json) {
    return GuestSnapshot(
      name: (json['name'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      snaptime: (json['snaptime'] as num?)?.toInt(),
      hasVmState: json['vmstate'] == 1 || json['vmstate'] == true,
      parent: json['parent']?.toString(),
    );
  }
}

class GuestHardwareItem {
  final String key;
  final String label;
  final String value;
  final String category; // 'compute', 'disk', 'network', 'option'
  final bool resizable;

  const GuestHardwareItem({
    required this.key,
    required this.label,
    required this.value,
    required this.category,
    this.resizable = false,
  });
}

class GuestConfig {
  final Map<String, dynamic> raw;
  final int? cores;
  final int? sockets;
  final int? memoryMb;
  final int? swapMb;
  final String? osType;
  final bool onBoot;
  final bool protection;
  final String description;
  final String tags;
  final List<GuestHardwareItem> disks;
  final List<GuestHardwareItem> networks;
  final List<GuestHardwareItem> otherOptions;

  const GuestConfig({
    required this.raw,
    this.cores,
    this.sockets,
    this.memoryMb,
    this.swapMb,
    this.osType,
    required this.onBoot,
    required this.protection,
    required this.description,
    required this.tags,
    required this.disks,
    required this.networks,
    required this.otherOptions,
  });

  factory GuestConfig.fromJson(Map<String, dynamic> json) {
    final disks = <GuestHardwareItem>[];
    final networks = <GuestHardwareItem>[];
    final other = <GuestHardwareItem>[];

    final diskPattern = RegExp(r'^(scsi|virtio|sata|ide|efidisk|tpmstate|rootfs|mp)\d*$');
    final netPattern = RegExp(r'^net\d+$');
    const knownCoreKeys = {
      'cores',
      'sockets',
      'memory',
      'swap',
      'ostype',
      'onboot',
      'protection',
      'description',
      'tags',
      'digest',
    };

    final sortedKeys = json.keys.toList()..sort();
    for (final key in sortedKeys) {
      final value = json[key]?.toString() ?? '';
      if (knownCoreKeys.contains(key)) continue;

      if (diskPattern.hasMatch(key)) {
        final isCdrom = value.contains('media=cdrom');
        disks.add(
          GuestHardwareItem(
            key: key,
            label: key.toUpperCase(),
            value: value,
            category: 'disk',
            resizable: !isCdrom && !key.startsWith('efidisk') && !key.startsWith('tpmstate'),
          ),
        );
      } else if (netPattern.hasMatch(key)) {
        networks.add(
          GuestHardwareItem(
            key: key,
            label: key.toUpperCase(),
            value: value,
            category: 'network',
          ),
        );
      } else {
        other.add(
          GuestHardwareItem(
            key: key,
            label: key,
            value: value,
            category: 'option',
          ),
        );
      }
    }

    return GuestConfig(
      raw: Map<String, dynamic>.from(json),
      cores: (json['cores'] as num?)?.toInt(),
      sockets: (json['sockets'] as num?)?.toInt(),
      memoryMb: int.tryParse((json['memory'] ?? '').toString()),
      swapMb: int.tryParse((json['swap'] ?? '').toString()),
      osType: json['ostype']?.toString(),
      onBoot: json['onboot'] == 1 || json['onboot'] == true,
      protection: json['protection'] == 1 || json['protection'] == true,
      description: (json['description'] ?? '').toString(),
      tags: (json['tags'] ?? '').toString(),
      disks: disks,
      networks: networks,
      otherOptions: other,
    );
  }
}

class PveTaskStatus {
  final String upid;
  final String status; // 'running' or 'stopped'
  final String? exitStatus; // 'OK' or error message
  final String type;
  final String user;

  const PveTaskStatus({
    required this.upid,
    required this.status,
    this.exitStatus,
    required this.type,
    required this.user,
  });

  bool get isRunning => status == 'running';
  bool get isSuccess => status == 'stopped' && exitStatus == 'OK';

  factory PveTaskStatus.fromJson(String upid, Map<String, dynamic> json) {
    return PveTaskStatus(
      upid: upid,
      status: (json['status'] ?? 'unknown').toString(),
      exitStatus: json['exitstatus']?.toString(),
      type: (json['type'] ?? '').toString(),
      user: (json['user'] ?? '').toString(),
    );
  }
}
