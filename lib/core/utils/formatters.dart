import 'package:intl/intl.dart';

class PveFormatters {
  static String bytes(num? value, {int decimals = 1}) {
    if (value == null || value <= 0) return '0 B';
    const units = ['B', 'KiB', 'MiB', 'GiB', 'TiB', 'PiB'];
    var size = value.toDouble();
    var unitIndex = 0;
    while (size >= 1024 && unitIndex < units.length - 1) {
      size /= 1024;
      unitIndex++;
    }
    return '${size.toStringAsFixed(unitIndex == 0 ? 0 : decimals)} ${units[unitIndex]}';
  }

  static String percent(num? ratio, {int decimals = 1}) {
    if (ratio == null || ratio.isNaN || ratio.isInfinite) return '0.0%';
    final clamped = (ratio.toDouble() * 100).clamp(0.0, 100.0);
    return '${clamped.toStringAsFixed(decimals)}%';
  }

  static String uptime(int? seconds) {
    if (seconds == null || seconds <= 0) return 'Detenido';
    final days = seconds ~/ 86400;
    final hours = (seconds % 86400) ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    if (days > 0) return '${days}d ${hours}h ${minutes}m';
    if (hours > 0) return '${hours}h ${minutes}m';
    return '${minutes}m';
  }

  static String timestamp(int? unixSeconds) {
    if (unixSeconds == null || unixSeconds <= 0) return '—';
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000);
    return DateFormat('dd/MM/yyyy HH:mm').format(dt);
  }

  static String shortTime(int? unixSeconds) {
    if (unixSeconds == null || unixSeconds <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000);
    return DateFormat('HH:mm').format(dt);
  }

  /// Parses an official Proxmox VE UPID string:
  /// `UPID:<node>:<pid>:<pstart>:<starttime>:<type>:<id>:<user>:`
  static Map<String, String>? parseUpid(String upid) {
    final regex = RegExp(
      r'^UPID:([^:]+):([0-9A-Fa-f]+):([0-9A-Fa-f]+):([0-9A-Fa-f]+):([^:]+):([^:]*):([^:]+):$',
    );
    final match = regex.firstMatch(upid.trim());
    if (match == null) return null;
    return {
      'node': match.group(1)!,
      'pid': match.group(2)!,
      'pstart': match.group(3)!,
      'starttime': match.group(4)!,
      'type': match.group(5)!,
      'id': match.group(6)!,
      'user': match.group(7)!,
    };
  }
}
