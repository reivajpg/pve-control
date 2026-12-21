enum RrdTimeframe {
  hour('hour', '1h'),
  day('day', '24h'),
  week('week', '7d'),
  month('month', '30d'),
  year('year', '1a');

  final String apiValue;
  final String label;

  const RrdTimeframe(this.apiValue, this.label);
}

class PveVersionInfo {
  final String version;
  final String release;
  final String repoid;

  const PveVersionInfo({
    required this.version,
    required this.release,
    required this.repoid,
  });

  factory PveVersionInfo.fromJson(Map<String, dynamic> json) {
    return PveVersionInfo(
      version: (json['version'] ?? '').toString(),
      release: (json['release'] ?? '').toString(),
      repoid: (json['repoid'] ?? '').toString(),
    );
  }
}

class ClusterStatusEntry {
  final String id;
  final String name;
  final String type; // 'cluster' or 'node'
  final bool online;
  final bool? quorate;
  final int? nodes;
  final String? ip;

  const ClusterStatusEntry({
    required this.id,
    required this.name,
    required this.type,
    required this.online,
    this.quorate,
    this.nodes,
    this.ip,
  });

  factory ClusterStatusEntry.fromJson(Map<String, dynamic> json) {
    return ClusterStatusEntry(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      type: (json['type'] ?? '').toString(),
      online: json['online'] == 1 || json['online'] == true,
      quorate: json['quorate'] == null
          ? null
          : (json['quorate'] == 1 || json['quorate'] == true),
      nodes: (json['nodes'] as num?)?.toInt(),
      ip: json['ip']?.toString(),
    );
  }
}

class NodeSummary {
  final String node;
  final String status;
  final double cpu;
  final int maxCpu;
  final int mem;
  final int maxMem;
  final int disk;
  final int maxDisk;
  final int uptime;

  const NodeSummary({
    required this.node,
    required this.status,
    required this.cpu,
    required this.maxCpu,
    required this.mem,
    required this.maxMem,
    required this.disk,
    required this.maxDisk,
    required this.uptime,
  });

  bool get isOnline => status == 'online';
  double get memRatio => maxMem > 0 ? mem / maxMem : 0.0;
  double get diskRatio => maxDisk > 0 ? disk / maxDisk : 0.0;

  factory NodeSummary.fromJson(Map<String, dynamic> json) {
    return NodeSummary(
      node: (json['node'] ?? '').toString(),
      status: (json['status'] ?? 'unknown').toString(),
      cpu: (json['cpu'] as num?)?.toDouble() ?? 0.0,
      maxCpu: (json['maxcpu'] as num?)?.toInt() ?? 0,
      mem: (json['mem'] as num?)?.toInt() ?? 0,
      maxMem: (json['maxmem'] as num?)?.toInt() ?? 0,
      disk: (json['disk'] as num?)?.toInt() ?? 0,
      maxDisk: (json['maxdisk'] as num?)?.toInt() ?? 0,
      uptime: (json['uptime'] as num?)?.toInt() ?? 0,
    );
  }
}

class NodeDetailedStatus {
  final String node;
  final String pveVersion;
  final String kernelVersion;
  final String cpuModel;
  final int cpuSockets;
  final int cpuCores;
  final int cpuThreads;
  final double cpuUsage;
  final int memUsed;
  final int memTotal;
  final int swapUsed;
  final int swapTotal;
  final int rootfsUsed;
  final int rootfsTotal;
  final int uptime;
  final List<double> loadAvg;

  const NodeDetailedStatus({
    required this.node,
    required this.pveVersion,
    required this.kernelVersion,
    required this.cpuModel,
    required this.cpuSockets,
    required this.cpuCores,
    required this.cpuThreads,
    required this.cpuUsage,
    required this.memUsed,
    required this.memTotal,
    required this.swapUsed,
    required this.swapTotal,
    required this.rootfsUsed,
    required this.rootfsTotal,
    required this.uptime,
    required this.loadAvg,
  });

  double get memRatio => memTotal > 0 ? memUsed / memTotal : 0.0;
  double get rootfsRatio => rootfsTotal > 0 ? rootfsUsed / rootfsTotal : 0.0;
  double get swapRatio => swapTotal > 0 ? swapUsed / swapTotal : 0.0;

  factory NodeDetailedStatus.fromJson(String node, Map<String, dynamic> json) {
    final cpuinfo = json['cpuinfo'] as Map<String, dynamic>? ?? const {};
    final memory = json['memory'] as Map<String, dynamic>? ?? const {};
    final swap = json['swap'] as Map<String, dynamic>? ?? const {};
    final rootfs = json['rootfs'] as Map<String, dynamic>? ?? const {};
    final rawLoad = json['loadavg'] as List<dynamic>? ?? const [];

    return NodeDetailedStatus(
      node: node,
      pveVersion: (json['pveversion'] ?? 'Desconocida').toString(),
      kernelVersion: (json['kversion'] ?? 'Desconocido').toString(),
      cpuModel: (cpuinfo['model'] ?? 'CPU').toString(),
      cpuSockets: (cpuinfo['sockets'] as num?)?.toInt() ?? 1,
      cpuCores: (cpuinfo['cores'] as num?)?.toInt() ?? 1,
      cpuThreads: (cpuinfo['cpus'] as num?)?.toInt() ?? 1,
      cpuUsage: (json['cpu'] as num?)?.toDouble() ?? 0.0,
      memUsed: (memory['used'] as num?)?.toInt() ?? 0,
      memTotal: (memory['total'] as num?)?.toInt() ?? 0,
      swapUsed: (swap['used'] as num?)?.toInt() ?? 0,
      swapTotal: (swap['total'] as num?)?.toInt() ?? 0,
      rootfsUsed: (rootfs['used'] as num?)?.toInt() ?? 0,
      rootfsTotal: (rootfs['total'] as num?)?.toInt() ?? 0,
      uptime: (json['uptime'] as num?)?.toInt() ?? 0,
      loadAvg: rawLoad
          .map((e) => double.tryParse(e.toString()) ?? 0.0)
          .toList(growable: false),
    );
  }
}

class RrdDataPoint {
  final int time;
  final double? cpu;
  final double? memUsed;
  final double? memTotal;
  final double? netIn;
  final double? netOut;
  final double? loadAvg;
  final double? ioWait;

  const RrdDataPoint({
    required this.time,
    this.cpu,
    this.memUsed,
    this.memTotal,
    this.netIn,
    this.netOut,
    this.loadAvg,
    this.ioWait,
  });

  double get cpuPercent => ((cpu ?? 0.0) * 100).clamp(0.0, 100.0);

  double get memPercent {
    if (memUsed == null || memTotal == null || memTotal! <= 0) return 0.0;
    return ((memUsed! / memTotal!) * 100).clamp(0.0, 100.0);
  }

  factory RrdDataPoint.fromJson(Map<String, dynamic> json) {
    return RrdDataPoint(
      time: (json['time'] as num?)?.toInt() ?? 0,
      cpu: (json['cpu'] as num?)?.toDouble(),
      // Node RRD uses memused/memtotal; Guest RRD uses mem/maxmem
      memUsed: (json['memused'] as num?)?.toDouble() ??
          (json['mem'] as num?)?.toDouble(),
      memTotal: (json['memtotal'] as num?)?.toDouble() ??
          (json['maxmem'] as num?)?.toDouble(),
      netIn: (json['netin'] as num?)?.toDouble(),
      netOut: (json['netout'] as num?)?.toDouble(),
      loadAvg: (json['loadavg'] as num?)?.toDouble(),
      ioWait: (json['iowait'] as num?)?.toDouble(),
    );
  }
}

class ClusterOverview {
  final String? clusterName;
  final bool? quorate;
  final List<NodeSummary> nodes;
  final int totalVms;
  final int runningVms;
  final int totalContainers;
  final int runningContainers;

  const ClusterOverview({
    this.clusterName,
    this.quorate,
    required this.nodes,
    required this.totalVms,
    required this.runningVms,
    required this.totalContainers,
    required this.runningContainers,
  });

  int get onlineNodes => nodes.where((n) => n.isOnline).length;
  int get totalCpus => nodes.fold(0, (sum, n) => sum + n.maxCpu);
  double get averageCpu {
    final active = nodes.where((n) => n.isOnline).toList();
    if (active.isEmpty) return 0.0;
    return active.fold(0.0, (sum, n) => sum + n.cpu) / active.length;
  }

  int get usedMem => nodes.fold(0, (sum, n) => sum + n.mem);
  int get totalMem => nodes.fold(0, (sum, n) => sum + n.maxMem);
  double get memRatio => totalMem > 0 ? usedMem / totalMem : 0.0;

  int get usedDisk => nodes.fold(0, (sum, n) => sum + n.disk);
  int get totalDisk => nodes.fold(0, (sum, n) => sum + n.maxDisk);
  double get diskRatio => totalDisk > 0 ? usedDisk / totalDisk : 0.0;
}
