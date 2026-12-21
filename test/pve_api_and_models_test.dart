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
import 'package:pve_control/features/storage/models/storage_models.dart';
import 'package:pve_control/features/terminal/data/termproxy_service.dart';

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

  group('TermProxyProtocol & Storage models', () {
    test('builds valid Proxmox termproxy frames including UTF-8 byte length', () {
      expect(
        TermProxyProtocol.buildAuthMessage('root@pam', 'PVE:ticket+abc'),
        'root@pam:PVE:ticket+abc\n',
      );
      expect(TermProxyProtocol.buildDataMessage('ls -la\n'), '0:7:ls -la\n');
      // 'ñ' is 2 bytes in UTF-8
      expect(TermProxyProtocol.buildDataMessage('ñ'), '0:2:ñ');
      expect(TermProxyProtocol.buildResizeMessage(120, 40), '1:120:40:');

      const server = ServerProfile(
        id: 'srv-ws',
        name: 'Lab',
        host: '10.0.0.5',
        port: 8006,
        useHttps: true,
        authType: PveAuthType.apiToken,
        username: 'root',
        tokenId: 't',
      );
      final target = TerminalTarget.guest(
        node: 'pve1',
        type: GuestType.lxc,
        vmid: 105,
        name: 'nginx',
      );
      const ticket = TermProxyTicket(
        user: 'root@pam',
        ticket: 'PVE:term/123',
        port: 5900,
        upid: 'UPID:pve1:...',
      );

      expect(target.termProxyApiPath, '/nodes/pve1/lxc/105/termproxy');
      final url = TermProxyProtocol.buildWebSocketUrl(
        server: server,
        target: target,
        ticket: ticket,
      );
      expect(
        url,
        'wss://10.0.0.5:8006/api2/json/nodes/pve1/lxc/105/vncwebsocket?port=5900&vncticket=PVE%3Aterm%2F123',
      );
    });

    test('parses LXC/QEMU disks and storage content items accurately', () {
      final lxcMp = ParsedGuestDisk.parse(
        'mp0',
        'tank-zfs:subvol-105-disk-1,mp=/mnt/media,size=120G,backup=1',
      );
      expect(lxcMp.storageName, 'tank-zfs');
      expect(lxcMp.volumeRef, 'subvol-105-disk-1');
      expect(lxcMp.mountPoint, '/mnt/media');
      expect(lxcMp.sizeLabel, '120G');
      expect(lxcMp.resizable, isTrue);

      final cdrom = ParsedGuestDisk.parse(
        'ide2',
        'local:iso/ubuntu.iso,media=cdrom',
      );
      expect(cdrom.isCdrom, isTrue);
      expect(cdrom.resizable, isFalse);

      final item = StorageContentItem.fromJson('pve1', 'local', {
        'volid': 'local:backup/vzdump-lxc-105-2026_12_21.tar.zst',
        'content': 'backup',
        'format': 'tar.zst',
        'size': 524288000,
        'vmid': 105,
        'protected': 1,
      });
      expect(item.shortName, 'vzdump-lxc-105-2026_12_21.tar.zst');
      expect(item.isBackup, isTrue);
      expect(item.isProtected, isTrue);
    });
  });
}
