import 'dart:convert';

enum PveAuthType {
  apiToken,
  ticket,
}

class ServerProfile {
  final String id;
  final String name;
  final String host;
  final int port;
  final bool useHttps;
  final bool allowSelfSignedCert;
  final PveAuthType authType;

  /// Username without realm, e.g. "root" or "admin"
  final String username;

  /// Proxmox realm, e.g. "pam", "pve", or custom realm
  final String realm;

  /// Only used when [authType] == [PveAuthType.apiToken]
  final String? tokenId;

  /// Optional extra HTTP headers (e.g., Cloudflare Access / reverse proxy)
  final Map<String, String> customHeaders;

  const ServerProfile({
    required this.id,
    required this.name,
    required this.host,
    this.port = 8006,
    this.useHttps = true,
    this.allowSelfSignedCert = false,
    required this.authType,
    required this.username,
    this.realm = 'pam',
    this.tokenId,
    this.customHeaders = const {},
  });

  String get fullUsername => username.contains('@') ? username : '$username@$realm';

  String get normalizedHost {
    var clean = host.trim();
    clean = clean.replaceFirst(RegExp(r'^https?://', caseSensitive: false), '');
    while (clean.endsWith('/')) {
      clean = clean.substring(0, clean.length - 1);
    }
    return clean;
  }

  String get baseUrl {
    final scheme = useHttps ? 'https' : 'http';
    return '$scheme://$normalizedHost:$port/api2/json';
  }

  String get displayEndpoint => '$normalizedHost:$port';

  ServerProfile copyWith({
    String? id,
    String? name,
    String? host,
    int? port,
    bool? useHttps,
    bool? allowSelfSignedCert,
    PveAuthType? authType,
    String? username,
    String? realm,
    String? tokenId,
    Map<String, String>? customHeaders,
  }) {
    return ServerProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      host: host ?? this.host,
      port: port ?? this.port,
      useHttps: useHttps ?? this.useHttps,
      allowSelfSignedCert: allowSelfSignedCert ?? this.allowSelfSignedCert,
      authType: authType ?? this.authType,
      username: username ?? this.username,
      realm: realm ?? this.realm,
      tokenId: tokenId ?? this.tokenId,
      customHeaders: customHeaders ?? this.customHeaders,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'host': host,
        'port': port,
        'useHttps': useHttps,
        'allowSelfSignedCert': allowSelfSignedCert,
        'authType': authType.name,
        'username': username,
        'realm': realm,
        'tokenId': tokenId,
        'customHeaders': customHeaders,
      };

  factory ServerProfile.fromJson(Map<String, dynamic> json) {
    final rawHeaders = json['customHeaders'];
    final headers = <String, String>{};
    if (rawHeaders is Map) {
      for (final entry in rawHeaders.entries) {
        headers[entry.key.toString()] = entry.value.toString();
      }
    }
    return ServerProfile(
      id: json['id'] as String,
      name: json['name'] as String,
      host: json['host'] as String,
      port: (json['port'] as num?)?.toInt() ?? 8006,
      useHttps: json['useHttps'] as bool? ?? true,
      allowSelfSignedCert: json['allowSelfSignedCert'] as bool? ?? false,
      authType: PveAuthType.values.firstWhere(
        (e) => e.name == json['authType'],
        orElse: () => PveAuthType.apiToken,
      ),
      username: json['username'] as String? ?? 'root',
      realm: json['realm'] as String? ?? 'pam',
      tokenId: json['tokenId'] as String?,
      customHeaders: headers,
    );
  }

  String toJsonString() => jsonEncode(toJson());
}

class ServerCredentials {
  /// Holds the API Token secret when [PveAuthType.apiToken]
  /// or the user password when [PveAuthType.ticket].
  final String secret;

  const ServerCredentials({required this.secret});
}
