import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import '../models/server_profile.dart';
import 'pve_api_exception.dart';
import 'pve_auth_ticket.dart';

/// Official Proxmox VE REST API (/api2/json) client.
///
/// Supports:
/// - API Token authentication (`Authorization: PVEAPIToken=user@realm!tokenid=secret`)
/// - Ticket authentication (`POST /access/ticket` + `Cookie: PVEAuthCookie=...` + `CSRFPreventionToken`)
/// - Two-Factor Authentication (TOTP via `tfa-challenge` for PVE 7/8+)
/// - Per-server opt-in for self-signed TLS certificates
class PveApiClient {
  final ServerProfile server;
  final ServerCredentials credentials;
  final Dio _dio;

  PveAuthTicket? _cachedTicket;

  PveApiClient({
    required this.server,
    required this.credentials,
    Dio? dio,
    Duration connectTimeout = const Duration(seconds: 12),
    Duration receiveTimeout = const Duration(seconds: 20),
  }) : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: server.baseUrl,
                connectTimeout: connectTimeout,
                receiveTimeout: receiveTimeout,
                headers: {
                  'Accept': 'application/json',
                  ...server.customHeaders,
                },
              ),
            ) {
    if (dio == null) {
      _configureHttpAdapter();
    }
  }

  void _configureHttpAdapter() {
    _dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () {
        final client = HttpClient();
        client.badCertificateCallback =
            (X509Certificate cert, String host, int port) {
          return server.allowSelfSignedCert;
        };
        return client;
      },
    );
  }

  PveAuthTicket? get cachedTicket => _cachedTicket;

  void clearSession() {
    _cachedTicket = null;
  }

  /// Returns HTTP headers (Authorization or Cookie + customHeaders) ready for
  /// WebSocket connections such as Proxmox VE `vncwebsocket` / `termproxy`.
  Future<Map<String, dynamic>> getWebSocketHeaders() async {
    final auth = await _buildAuthHeaders(isMutating: false);
    return {
      ...server.customHeaders,
      ...auth,
    };
  }

  /// Authenticates using username + password and optional [totpCode] / [tfaChallenge].
  ///
  /// Throws [PveApiException] with [PveErrorType.tfaRequired] and [tfaChallenge]
  /// when the server requests a second factor (Proxmox VE 7/8+).
  Future<PveAuthTicket> authenticate({
    String? totpCode,
    String? tfaChallenge,
  }) async {
    try {
      final Map<String, dynamic> formData;
      if (tfaChallenge != null && totpCode != null && totpCode.isNotEmpty) {
        formData = {
          'username': server.fullUsername,
          'tfa-challenge': tfaChallenge,
          'password': 'totp:${totpCode.trim()}',
        };
      } else {
        formData = {
          'username': server.fullUsername,
          'password': credentials.secret,
          if (totpCode != null && totpCode.isNotEmpty) 'otp': totpCode.trim(),
        };
      }

      final response = await _dio.post<Map<String, dynamic>>(
        '/access/ticket',
        data: formData,
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );

      final data = _extractDataMap(response.data);
      final ticket = PveAuthTicket.fromJson(data);

      final needTfa = data['NeedTFA'] == 1 ||
          data['NeedTFA'] == true ||
          ticket.isTfaChallenge;
      if (needTfa) {
        throw PveApiException(
          type: PveErrorType.tfaRequired,
          message: 'Se requiere código TOTP (2FA) para completar el acceso.',
          tfaChallenge: ticket.ticket.isNotEmpty ? ticket.ticket : null,
        );
      }

      if (ticket.ticket.isEmpty) {
        throw const PveApiException(
          type: PveErrorType.invalidResponse,
          message: 'El servidor no devolvió un ticket de sesión válido.',
        );
      }

      _cachedTicket = ticket;
      return ticket;
    } on PveApiException {
      rethrow;
    } on DioException catch (e) {
      throw _mapDioException(e);
    }
  }

  Future<Map<String, String>> _buildAuthHeaders({
    required bool isMutating,
  }) async {
    if (server.authType == PveAuthType.apiToken) {
      final tokenId = server.tokenId?.trim() ?? '';
      if (tokenId.isEmpty || credentials.secret.isEmpty) {
        throw const PveApiException(
          type: PveErrorType.unauthorized,
          message: 'API Token incompleto: faltan Token ID o Secret.',
        );
      }
      return {
        'Authorization':
            'PVEAPIToken=${server.fullUsername}!$tokenId=${credentials.secret}',
      };
    }

    if (_cachedTicket == null || _cachedTicket!.isExpired) {
      await authenticate();
    }

    final ticket = _cachedTicket!;
    return {
      'Cookie': 'PVEAuthCookie=${ticket.ticket}',
      if (isMutating && ticket.csrfPreventionToken.isNotEmpty)
        'CSRFPreventionToken': ticket.csrfPreventionToken,
    };
  }

  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) {
    return _request(
      method: 'GET',
      path: path,
      queryParameters: queryParameters,
    );
  }

  Future<dynamic> post(
    String path, {
    Map<String, dynamic>? data,
    Map<String, dynamic>? queryParameters,
  }) {
    return _request(
      method: 'POST',
      path: path,
      data: data,
      queryParameters: queryParameters,
    );
  }

  Future<dynamic> put(
    String path, {
    Map<String, dynamic>? data,
    Map<String, dynamic>? queryParameters,
  }) {
    return _request(
      method: 'PUT',
      path: path,
      data: data,
      queryParameters: queryParameters,
    );
  }

  Future<dynamic> delete(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) {
    return _request(
      method: 'DELETE',
      path: path,
      queryParameters: queryParameters,
    );
  }

  Future<dynamic> _request({
    required String method,
    required String path,
    Map<String, dynamic>? data,
    Map<String, dynamic>? queryParameters,
    bool retriedAfter401 = false,
  }) async {
    final isMutating = method != 'GET';
    try {
      final authHeaders = await _buildAuthHeaders(isMutating: isMutating);
      final response = await _dio.request<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: Options(
          method: method,
          contentType: isMutating ? Headers.formUrlEncodedContentType : null,
          headers: authHeaders,
        ),
      );
      return _extractDataField(response.data);
    } on PveApiException {
      rethrow;
    } on DioException catch (e) {
      if (e.response?.statusCode == 401 &&
          !retriedAfter401 &&
          server.authType == PveAuthType.ticket) {
        _cachedTicket = null;
        return _request(
          method: method,
          path: path,
          data: data,
          queryParameters: queryParameters,
          retriedAfter401: true,
        );
      }
      throw _mapDioException(e);
    }
  }

  dynamic _extractDataField(dynamic raw) {
    if (raw is Map<String, dynamic> && raw.containsKey('data')) {
      return raw['data'];
    }
    throw const PveApiException(
      type: PveErrorType.invalidResponse,
      message: 'Respuesta inesperada del servidor Proxmox VE.',
    );
  }

  Map<String, dynamic> _extractDataMap(dynamic raw) {
    final data = _extractDataField(raw);
    if (data is Map<String, dynamic>) {
      return data;
    }
    throw const PveApiException(
      type: PveErrorType.invalidResponse,
      message: 'El campo "data" no contiene un objeto JSON válido.',
    );
  }

  PveApiException _mapDioException(DioException e) {
    if (e.error is HandshakeException ||
        e.type == DioExceptionType.badCertificate) {
      return PveApiException(
        type: PveErrorType.tlsCertificate,
        message:
            'Certificado TLS no confiable. Activa "Permitir certificado autofirmado" si usas el certificado por defecto de Proxmox.',
        cause: e,
      );
    }

    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.connectionError) {
      return PveApiException(
        type: PveErrorType.network,
        message:
            'No se pudo conectar con ${server.displayEndpoint}. Verifica host, puerto y conectividad de red.',
        cause: e,
      );
    }

    final status = e.response?.statusCode;
    final serverMessage = e.response?.statusMessage ??
        (e.response?.data is Map ? e.response?.data['message']?.toString() : null);

    if (status == 401) {
      return PveApiException(
        type: PveErrorType.unauthorized,
        statusCode: status,
        message: serverMessage ?? 'Credenciales inválidas o sesión expirada.',
        cause: e,
      );
    }
    if (status == 403) {
      return PveApiException(
        type: PveErrorType.forbidden,
        statusCode: status,
        message: serverMessage ??
            'Permisos insuficientes en Proxmox VE para esta operación.',
        cause: e,
      );
    }
    if (status == 404) {
      return PveApiException(
        type: PveErrorType.notFound,
        statusCode: status,
        message: serverMessage ?? 'Recurso no encontrado en el nodo.',
        cause: e,
      );
    }
    if (status != null && status >= 500) {
      return PveApiException(
        type: PveErrorType.serverError,
        statusCode: status,
        message: serverMessage ?? 'Error interno en el servidor Proxmox VE ($status).',
        cause: e,
      );
    }

    return PveApiException(
      type: PveErrorType.unknown,
      statusCode: status,
      message: serverMessage ?? e.message ?? 'Error de comunicación con Proxmox VE.',
      cause: e,
    );
  }
}
