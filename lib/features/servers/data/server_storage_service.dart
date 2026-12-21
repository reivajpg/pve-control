import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/models/server_profile.dart';

class ServerStorageService {
  static const _serversKey = 'pve_control_servers_v1';
  static const _lastServerIdKey = 'pve_control_last_server_id';
  static const _secretPrefix = 'pve_control_secret_';

  final FlutterSecureStorage _secureStorage;

  const ServerStorageService({
    FlutterSecureStorage? secureStorage,
  }) : _secureStorage = secureStorage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  Future<List<ServerProfile>> loadServers() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_serversKey);
    if (raw == null || raw.isEmpty) return const [];
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .whereType<Map>()
        .map((e) => ServerProfile.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> saveServer(ServerProfile profile, {String? newSecret}) async {
    final servers = List<ServerProfile>.from(await loadServers());
    final index = servers.indexWhere((s) => s.id == profile.id);
    if (index >= 0) {
      servers[index] = profile;
    } else {
      servers.add(profile);
    }

    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(servers.map((s) => s.toJson()).toList());
    await prefs.setString(_serversKey, encoded);

    if (newSecret != null) {
      await _secureStorage.write(
        key: '$_secretPrefix${profile.id}',
        value: newSecret,
      );
    }
  }

  Future<void> deleteServer(String id) async {
    final servers = List<ServerProfile>.from(await loadServers())
      ..removeWhere((s) => s.id == id);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _serversKey,
      jsonEncode(servers.map((s) => s.toJson()).toList()),
    );
    await _secureStorage.delete(key: '$_secretPrefix$id');

    if (prefs.getString(_lastServerIdKey) == id) {
      await prefs.remove(_lastServerIdKey);
    }
  }

  Future<ServerCredentials> getCredentials(String serverId) async {
    final secret = await _secureStorage.read(key: '$_secretPrefix$serverId');
    return ServerCredentials(secret: secret ?? '');
  }

  Future<String?> getLastServerId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_lastServerIdKey);
  }

  Future<void> setLastServerId(String? id) async {
    final prefs = await SharedPreferences.getInstance();
    if (id == null) {
      await prefs.remove(_lastServerIdKey);
    } else {
      await prefs.setString(_lastServerIdKey, id);
    }
  }
}
