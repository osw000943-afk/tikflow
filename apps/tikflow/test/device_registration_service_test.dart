import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tikflow/auth/token_store.dart';
import 'package:tikflow/networking/api_client.dart';
import 'package:tikflow/services/device_registration_service.dart';

http.Response _json(Object body, int status) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

void main() {
  test('registers an ios device with a valid opaque id and agent hash',
      () async {
    var calls = 0;
    final api = ApiClient(
      httpClient: MockClient((request) async {
        calls++;
        expect(request.url.path, '/api/friend/devices/register');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['id'], matches(RegExp(r'^[A-Za-z0-9_-]{8,64}$')));
        expect(body['platform'], 'ios');
        expect(body['kind'], 'mobile');
        expect(body['agent_hash'], matches(RegExp(r'^[A-Za-z0-9]{16,64}$')));
        expect(body['client_version'], isA<String>());
        return _json({'ok': true, 'device': {'id': body['id']}}, 200);
      }),
    );

    final service = DeviceRegistrationService(
      api: api,
      tokenStore: InMemoryTokenStore(),
    );

    final first = await service.ensureRegistered();
    final second = await service.ensureRegistered();

    expect(first, second);
    expect(calls, 1, reason: 'registration is cached per session');
  });
}
