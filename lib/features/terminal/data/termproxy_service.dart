import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../../core/models/server_profile.dart';
import '../../../core/network/pve_api_client.dart';
import '../../guests/models/guest_models.dart';

class TerminalTarget {
  final String node;
  final GuestType? guestType;
  final int? vmid;
  final String title;

  const TerminalTarget.node({
    required this.node,
  })  : guestType = null,
        vmid = null,
        title = 'Nodo $node';

  TerminalTarget.guest({
    required this.node,
    required GuestType type,
    required int this.vmid,
    required String name,
  })  : guestType = type,
        title = '${type.shortLabel} $vmid • $name';

  bool get isGuest => guestType != null && vmid != null;

  String get termProxyApiPath => isGuest
      ? '/nodes/$node/${guestType!.apiPath}/$vmid/termproxy'
      : '/nodes/$node/termproxy';

  String get websocketApiPath => isGuest
      ? '/nodes/$node/${guestType!.apiPath}/$vmid/vncwebsocket'
      : '/nodes/$node/vncwebsocket';
}

class TermProxyTicket {
  final String user;
  final String ticket;
  final int port;
  final String upid;

  const TermProxyTicket({
    required this.user,
    required this.ticket,
    required this.port,
    required this.upid,
  });

  factory TermProxyTicket.fromJson(Map<String, dynamic> json) {
    return TermProxyTicket(
      user: (json['user'] ?? '').toString(),
      ticket: (json['ticket'] ?? '').toString(),
      port: int.tryParse((json['port'] ?? '').toString()) ?? 0,
      upid: (json['upid'] ?? '').toString(),
    );
  }
}

/// Official Proxmox VE `termproxy` WebSocket framing protocol helpers.
class TermProxyProtocol {
  static const String keepAliveMessage = '2';

  static String buildAuthMessage(String user, String ticket) {
    return '$user:$ticket\n';
  }

  /// Proxmox VE expects byte length (UTF-8), not UTF-16 code units.
  static String buildDataMessage(String input) {
    final byteLen = utf8.encode(input).length;
    return '0:$byteLen:$input';
  }

  static String buildResizeMessage(int cols, int rows) {
    final safeCols = cols < 1 ? 80 : cols;
    final safeRows = rows < 1 ? 24 : rows;
    return '1:$safeCols:$safeRows:';
  }

  static String buildWebSocketUrl({
    required ServerProfile server,
    required TerminalTarget target,
    required TermProxyTicket ticket,
  }) {
    final scheme = server.useHttps ? 'wss' : 'ws';
    final encodedTicket = Uri.encodeQueryComponent(ticket.ticket);
    return '$scheme://${server.normalizedHost}:${server.port}'
        '/api2/json${target.websocketApiPath}'
        '?port=${ticket.port}&vncticket=$encodedTicket';
  }
}

class TermProxySession {
  final PveApiClient _client;
  final TerminalTarget target;

  WebSocket? _socket;
  StreamSubscription<dynamic>? _subscription;
  Timer? _keepAliveTimer;
  bool _authenticated = false;
  bool _closed = false;

  TermProxySession({
    required PveApiClient client,
    required this.target,
  }) : _client = client;

  bool get isConnected => _socket != null && !_closed;

  Future<void> connect({
    required int initialCols,
    required int initialRows,
    required void Function(String data) onOutput,
    required void Function() onConnected,
    required void Function(String? reason) onDisconnected,
  }) async {
    await disconnect();
    _closed = false;
    _authenticated = false;

    final rawTicket = await _client.post(target.termProxyApiPath);
    final ticket = TermProxyTicket.fromJson(
      Map<String, dynamic>.from(rawTicket as Map),
    );
    if (ticket.ticket.isEmpty || ticket.port <= 0) {
      throw StateError('Proxmox VE no devolvió un ticket termproxy válido.');
    }

    final wsUrl = TermProxyProtocol.buildWebSocketUrl(
      server: _client.server,
      target: target,
      ticket: ticket,
    );
    final headers = await _client.getWebSocketHeaders();

    final httpClient = HttpClient();
    httpClient.badCertificateCallback =
        (X509Certificate cert, String host, int port) {
      return _client.server.allowSelfSignedCert;
    };

    final socket = await WebSocket.connect(
      wsUrl,
      headers: headers,
      protocols: const ['binary'],
      customClient: httpClient,
    );
    _socket = socket;

    // 1. Send Proxmox termproxy authentication handshake
    socket.add(
      utf8.encode(TermProxyProtocol.buildAuthMessage(ticket.user, ticket.ticket)),
    );

    _subscription = socket.listen(
      (event) {
        final String decoded;
        if (event is List<int>) {
          decoded = utf8.decode(event, allowMalformed: true);
        } else if (event is String) {
          decoded = event;
        } else {
          return;
        }

        if (!_authenticated) {
          _authenticated = true;
          onConnected();
          sendResize(initialCols, initialRows);
          _startKeepAlive();
          // Strip initial "OK" acknowledgment sent by Proxmox termproxy
          if (decoded == 'OK') {
            return;
          }
          if (decoded.startsWith('OK')) {
            final rest = decoded.substring(2);
            if (rest.isNotEmpty) onOutput(rest);
            return;
          }
        }

        if (decoded.isNotEmpty) {
          onOutput(decoded);
        }
      },
      onError: (Object err) {
        if (!_closed) {
          _closed = true;
          _stopKeepAlive();
          onDisconnected('Error de conexión: $err');
        }
      },
      onDone: () {
        if (!_closed) {
          _closed = true;
          _stopKeepAlive();
          onDisconnected('Sesión de terminal finalizada.');
        }
      },
      cancelOnError: true,
    );
  }

  void sendInput(String text) {
    final socket = _socket;
    if (socket == null || _closed || text.isEmpty) return;
    socket.add(utf8.encode(TermProxyProtocol.buildDataMessage(text)));
  }

  void sendResize(int cols, int rows) {
    final socket = _socket;
    if (socket == null || _closed || !_authenticated) return;
    socket.add(utf8.encode(TermProxyProtocol.buildResizeMessage(cols, rows)));
  }

  void _startKeepAlive() {
    _stopKeepAlive();
    _keepAliveTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      final socket = _socket;
      if (socket != null && !_closed) {
        socket.add(utf8.encode(TermProxyProtocol.keepAliveMessage));
      }
    });
  }

  void _stopKeepAlive() {
    _keepAliveTimer?.cancel();
    _keepAliveTimer = null;
  }

  Future<void> disconnect() async {
    _closed = true;
    _stopKeepAlive();
    await _subscription?.cancel();
    _subscription = null;
    try {
      await _socket?.close();
    } catch (_) {}
    _socket = null;
  }
}
