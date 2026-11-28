import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tikflow/networking/api_client.dart';
import 'package:tikflow/networking/api_exception.dart';
import 'package:tikflow/services/vpn_configuration_service.dart';

http.Response _json(Object body, int status) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

void main() {
  test('builds Xray JSON from the backend VLESS uri', () async {
    final api = ApiClient(
      httpClient: MockClient((request) async {
        expect(request.url.path, '/api/vpn/config');
        expect(request.url.queryParameters['device'], 'device-123');
        return _json({
          'ok': true,
          'ready': true,
          'server_ready': true,
          'account_ready': true,
          'config_ready': true,
          'uri':
              'vless://11111111-1111-1111-1111-111111111111@example.com:23952?encryption=none&type=tcp&security=none#TikFlow',
          'config': {
            'uuid': '11111111-1111-1111-1111-111111111111',
            'address': 'example.com',
            'port': 23952,
            'network': 'tcp',
            'security': 'none',
            'name': 'TikFlow',
            'mtu': 1400,
          },
          'mode': 'tcp',
        }, 200);
      }),
    );

    final service = VpnConfigurationService(api: api);
    final prepared = await service.prepare(deviceId: 'device-123');

    final decoded = jsonDecode(prepared.xrayConfig) as Map<String, dynamic>;
    expect(decoded['outbounds'], isA<List<dynamic>>());
    final outbounds = decoded['outbounds'] as List<dynamic>;
    expect(
      outbounds.any((o) => o is Map && o['protocol'] == 'vless'),
      isTrue,
    );
    expect(prepared.remark, 'TikFlow');
  });

  test('refuses to start when the account is not ready', () async {
    final api = ApiClient(
      httpClient: MockClient((_) async => _json({
            'ok': true,
            'ready': false,
            'server_ready': true,
            'account_ready': false,
            'config_ready': true,
            'uri': 'vless://x@y:1?type=tcp',
          }, 200)),
    );
    final service = VpnConfigurationService(api: api);

    await expectLater(
      service.prepare(deviceId: 'device-123'),
      throwsA(isA<ApiException>()
          .having((e) => e.code, 'code', 'account_unavailable')),
    );
  });

  test('refuses to start when server is not ready', () async {
    final api = ApiClient(
      httpClient: MockClient((_) async => _json({
            'ok': true,
            'ready': false,
            'server_ready': false,
            'account_ready': true,
            'config_ready': true,
            'uri': 'vless://x@y:1?type=tcp',
          }, 200)),
    );
    final service = VpnConfigurationService(api: api);

    await expectLater(
      service.prepare(deviceId: 'device-123'),
      throwsA(isA<ApiException>()
          .having((e) => e.code, 'code', 'not_ready')),
    );
  });
}
