import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tikflow/networking/api_client.dart';
import 'package:tikflow/services/server_status_service.dart';

void main() {
  test('health check reports the real DNS error', () async {
    final api = ApiClient(
      httpClient: MockClient((_) async {
        throw http.ClientException('Failed host lookup: vn-hn.cldcode.host');
      }),
    );
    final service = ServerStatusService(api: api);

    await service.check();

    expect(service.health, isNull);
    expect(service.error, contains('DNS'));
    expect(service.error, isNot('Không kết nối được máy chủ.'));
  });

  test('health check reports TLS failure precisely', () async {
    final api = ApiClient(
      httpClient: MockClient((_) async {
        throw http.ClientException('HandshakeException: bad certificate');
      }),
    );
    final service = ServerStatusService(api: api);

    await service.check();

    expect(service.error, contains('TLS'));
  });

  test('health check accepts a real successful HTTPS response', () async {
    final api = ApiClient(
      httpClient: MockClient((_) async {
        return http.Response.bytes(
          utf8.encode(jsonEncode({
            'ok': true,
            'service': 'tiktunnel-control',
            'api_version': 2,
            'mode': 'ws',
            'uptime_s': 10,
          })),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    final service = ServerStatusService(api: api);

    await service.check();

    expect(service.error, isNull);
    expect(service.health?.service, 'tiktunnel-control');
    expect(service.health?.latencyMs, isNotNull);
  });
}
