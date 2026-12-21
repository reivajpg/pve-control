import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_control/core/models/server_profile.dart';
import 'package:pve_control/core/network/pve_api_client.dart';
import 'package:pve_control/core/network/pve_api_exception.dart';
import 'package:pve_control/core/utils/formatters.dart';
import 'package:pve_control/features/cluster/models/cluster_models.dart';
import 'package:pve_control/features/guests/models/guest_models.dart';

class _MockAdapter implements HttpClientAdapter {
  final ResponseBody Function(RequestOptions options) handler;

  _MockAdapter(this.handler);

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return handler(options);
  }
}

ResponseBody _jsonResponse(Map<String, dynamic> body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  group('ServerProfile', () {
    test('normalizes host and constructs official /api2/json baseUrl', () {
      const profile = ServerProfile(
        id: 'srv-1',
        name: 'Lab',
        host: 'https://pve.example.local///',
        port: 8006,
        useHttps: true,
        allowSelfSignedCert: true,
        authType: PveAuthType.apiToken,
        username: 'admin',
        realm: 'pve',
        tokenId: 'mobile',
      );

      expect(profile.normalizedHost, 'pve.example.local');
      expect(profile.baseUrl, 'https://pve.example.local:8006/api2/json');
      expect(profile.fullUsername, 'admin@pve');

      final roundTrip = ServerProfile.fromJson(profile.toJson());
      expect(roundTrip.id, profile.id);
      expect(roundTrip.tokenId, 'mobile');
      expect(roundTrip.authType, PveAuthType.apiToken);
    });
  });

  group('PveApiClient authentication', () {
    test('sends PVEAPIToken header for API Token authentication', () async {
      String? capturedAuthHeader;
      const profile = ServerProfile(
        id: 'srv-token',
        name: 'Token Server',
        host: '10.0.0.10',
        authType: PveAuthType.apiToken,
        username: 'root',
        realm: 'pam',
        tokenId: 'ci-token',
      );

      final dio = Dio(BaseOptions(baseUrl: profile.baseUrl))
        ..httpClientAdapter = _MockAdapter((options) {
          capturedAuthHeader = options.headers['Authorization']?.toString();
          return _jsonResponse({
            'data': {'version': '8.3.0', 'release': '8.3', 'repoid': 'abc123'},
          });
        });

      final client = PveApiClient(
        server: profile,
        credentials: const ServerCredentials(secret: 'secret-uuid-1234'),
        dio: dio,
      );

      final versionData = await client.get('/version');
      expect(
        capturedAuthHeader,
        'PVEAPIToken=root@pam!ci-token=secret-uuid-1234',
      );
      expect(PveVersionInfo.fromJson(versionData as Map<String, dynamic>).version, '8.3.0');
    });

    test('handles Proxmox 7/8+ TOTP tfa-challenge and CSRF token on POST', () async {
      const profile = ServerProfile(
        id: 'srv-totp',
        name: 'TOTP Server',
        host: '10.0.0.11',
        authType: PveAuthType.ticket,
        username: 'root',
        realm: 'pam',
      );

      String? capturedCsrf;
      String? capturedCookie;
      var authCalls = 0;

      final dio = Dio(BaseOptions(baseUrl: profile.baseUrl))
        ..httpClientAdapter = _MockAdapter((options) {
          if (options.path == '/access/ticket') {
            authCalls++;
            if (authCalls == 1) {
              return _jsonResponse({
                'data': {
                  'NeedTFA': 1,
                  'ticket': 'PVE:!tfa!challenge-xyz',
                  'username': 'root@pam',
                },
              });
            }
            return _jsonResponse({
              'data': {
                'ticket': 'PVE:root@pam:real-ticket',
                'CSRFPreventionToken': 'CSRF-TOKEN-999',
                'username': 'root@pam',
              },
            });
          }

          capturedCookie = options.headers['Cookie']?.toString();
          capturedCsrf = options.headers['CSRFPreventionToken']?.toString();
          return _jsonResponse({'data': 'UPID:pve1:00001234:0000ABCD:65F12345:qmstart:100:root@pam:'});
        });

      final client = PveApiClient(
        server: profile,
        credentials: const ServerCredentials(secret: 'my-password'),
        dio: dio,
      );

      String? challenge;
      try {
        await client.authenticate();
        fail('Expected PveApiException(tfaRequired)');
      } on PveApiException catch (e) {
        expect(e.requiresTotp, isTrue);
        challenge = e.tfaChallenge;
      }

      expect(challenge, 'PVE:!tfa!challenge-xyz');
      final ticket = await client.authenticate(
        totpCode: '654321',
        tfaChallenge: challenge,
      );
      expect(ticket.csrfPreventionToken, 'CSRF-TOKEN-999');

      final upid = await client.post('/nodes/pve1/qemu/100/status/start');
      expect(capturedCookie, 'PVEAuthCookie=PVE:root@pam:real-ticket');
      expect(capturedCsrf, 'CSRF-TOKEN-999');
      expect(PveFormatters.parseUpid(upid.toString())?['type'], 'qmstart');
    });
  });

  group('Domain models', () {
    test('parses GuestConfig disks, networks and compute fields', () {
      final config = GuestConfig.fromJson({
        'cores': 4,
        'sockets': 1,
        'memory': 4096,
        'onboot': 1,
        'protection': 0,
        'scsi0': 'local-lvm:vm-100-disk-0,size=32G',
        'ide2': 'local:iso/debian.iso,media=cdrom',
        'net0': 'virtio=BC:24:11:AA:BB:CC,bridge=vmbr0',
        'ostype': 'l26',
      });

      expect(config.cores, 4);
      expect(config.memoryMb, 4096);
      expect(config.onBoot, isTrue);
      expect(config.protection, isFalse);
      expect(config.disks.length, 2);
      expect(
        config.disks.firstWhere((d) => d.key == 'scsi0').resizable,
        isTrue,
      );
      expect(
        config.disks.firstWhere((d) => d.key == 'ide2').resizable,
        isFalse,
      );
      expect(config.networks.length, 1);
    });

    test('parses GuestSummary tags and RrdDataPoint percentages', () {
      final guest = GuestSummary.fromJson({
        'vmid': 101,
        'name': 'docker-host',
        'node': 'pve1',
        'type': 'lxc',
        'status': 'running',
        'cpu': 0.25,
        'maxcpu': 4,
        'mem': 1073741824,
        'maxmem': 4294967296,
        'tags': 'prod;docker',
      });

      expect(guest.type, GuestType.lxc);
      expect(guest.tags, ['prod', 'docker']);
      expect(guest.memRatio, closeTo(0.25, 0.001));

      final point = RrdDataPoint.fromJson({
        'time': 1730000000,
        'cpu': 0.42,
        'memused': 2048,
        'memtotal': 4096,
      });
      expect(point.cpuPercent, closeTo(42.0, 0.01));
      expect(point.memPercent, closeTo(50.0, 0.01));
    });
  });
}
