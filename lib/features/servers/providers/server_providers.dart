import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/server_profile.dart';
import '../../../core/network/pve_api_client.dart';
import '../../../core/network/pve_api_exception.dart';
import '../../cluster/data/cluster_repository.dart';
import '../../cluster/models/cluster_models.dart';
import '../data/server_storage_service.dart';

final serverStorageProvider = Provider<ServerStorageService>(
  (ref) => const ServerStorageService(),
);

class ServerListNotifier extends AsyncNotifier<List<ServerProfile>> {
  @override
  Future<List<ServerProfile>> build() {
    return ref.read(serverStorageProvider).loadServers();
  }

  Future<void> saveServer(ServerProfile profile, {String? secret}) async {
    await ref
        .read(serverStorageProvider)
        .saveServer(profile, newSecret: secret);
    state = AsyncData(await ref.read(serverStorageProvider).loadServers());
  }

  Future<void> deleteServer(String id) async {
    await ref.read(serverStorageProvider).deleteServer(id);
    state = AsyncData(await ref.read(serverStorageProvider).loadServers());
  }
}

final serverListProvider =
    AsyncNotifierProvider<ServerListNotifier, List<ServerProfile>>(
  ServerListNotifier.new,
);

class ActiveServerSession {
  final ServerProfile profile;
  final PveApiClient client;
  final PveVersionInfo version;

  const ActiveServerSession({
    required this.profile,
    required this.client,
    required this.version,
  });
}

class SessionState {
  final ActiveServerSession? session;
  final bool isConnecting;
  final String? errorMessage;
  final ServerProfile? pendingTotpServer;
  final PveApiClient? pendingTotpClient;
  final String? pendingTfaChallenge;

  const SessionState({
    this.session,
    this.isConnecting = false,
    this.errorMessage,
    this.pendingTotpServer,
    this.pendingTotpClient,
    this.pendingTfaChallenge,
  });

  bool get isConnected => session != null;
  bool get needsTotp => pendingTotpServer != null && pendingTotpClient != null;
}

class SessionController extends StateNotifier<SessionState> {
  final Ref _ref;

  SessionController(this._ref) : super(const SessionState());

  Future<bool> connect(ServerProfile profile) async {
    state = const SessionState(isConnecting: true);
    try {
      final storage = _ref.read(serverStorageProvider);
      final credentials = await storage.getCredentials(profile.id);
      final client = PveApiClient(server: profile, credentials: credentials);

      if (profile.authType == PveAuthType.ticket) {
        await client.authenticate();
      }

      final version = await ClusterRepository(client).getVersion();
      await storage.setLastServerId(profile.id);
      state = SessionState(
        session: ActiveServerSession(
          profile: profile,
          client: client,
          version: version,
        ),
      );
      return true;
    } on PveApiException catch (e) {
      if (e.requiresTotp) {
        final storage = _ref.read(serverStorageProvider);
        final credentials = await storage.getCredentials(profile.id);
        final client = PveApiClient(server: profile, credentials: credentials);
        state = SessionState(
          pendingTotpServer: profile,
          pendingTotpClient: client,
          pendingTfaChallenge: e.tfaChallenge,
          errorMessage: e.message,
        );
        return false;
      }
      state = SessionState(errorMessage: e.message);
      return false;
    } catch (e) {
      state = SessionState(errorMessage: 'Error inesperado al conectar: $e');
      return false;
    }
  }

  Future<bool> submitTotp(String code) async {
    final profile = state.pendingTotpServer;
    final client = state.pendingTotpClient;
    final challenge = state.pendingTfaChallenge;
    if (profile == null || client == null) return false;

    state = SessionState(
      isConnecting: true,
      pendingTotpServer: profile,
      pendingTotpClient: client,
      pendingTfaChallenge: challenge,
    );

    try {
      await client.authenticate(
        totpCode: code,
        tfaChallenge: challenge,
      );
      final version = await ClusterRepository(client).getVersion();
      await _ref.read(serverStorageProvider).setLastServerId(profile.id);
      state = SessionState(
        session: ActiveServerSession(
          profile: profile,
          client: client,
          version: version,
        ),
      );
      return true;
    } on PveApiException catch (e) {
      state = SessionState(
        pendingTotpServer: profile,
        pendingTotpClient: client,
        pendingTfaChallenge: challenge,
        errorMessage: e.message,
      );
      return false;
    }
  }

  void cancelTotp() {
    state = const SessionState();
  }

  void disconnect() {
    state.session?.client.clearSession();
    state = const SessionState();
  }
}

final sessionProvider =
    StateNotifierProvider<SessionController, SessionState>(
  (ref) => SessionController(ref),
);

final activeClientProvider = Provider<PveApiClient?>((ref) {
  return ref.watch(sessionProvider).session?.client;
});
