import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tikflow/networking/api_client.dart';
import 'package:tikflow/networking/api_exception.dart';
import 'package:tikflow/networking/server_config.dart';

http.Response _json(Object body, int status) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

void main() {
  test('login parses tokens and user', () async {
    final client = ApiClient(
      httpClient: MockClient((request) async {
        expect(request.url.path, '/api/tikfl/login');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['username'], 'friend1');
        return _json({
          'ok': true,
          'role': 'friend',
          'access_token': 'a',
          'refresh_token': 'r',
          'expires_in': 3600,
          'user': {'username': 'friend1', 'display_name': 'Friend 1'},
        }, 200);
      }),
    );

    final result = await client.login('friend1', 'pw');
    expect(result.accessToken, 'a');
    expect(result.refreshToken, 'r');
    expect(result.user.displayName, 'Friend 1');
  });

  test('maps invalid credentials to a typed exception', () async {
    final client = ApiClient(
      httpClient: MockClient((_) async =>
          _json({'ok': false, 'error': 'invalid_credentials'}, 401)),
    );

    await expectLater(
      client.login('x', 'y'),
      throwsA(isA<ApiException>()
          .having((e) => e.code, 'code', 'invalid_credentials')
          .having((e) => e.userMessage, 'message', contains('Sai tên'))),
    );
  });

  test('refreshes once on 401 and retries the request', () async {
    var meCalls = 0;
    final client = ApiClient(
      httpClient: MockClient((request) async {
        if (request.url.path == '/api/auth/me') {
          meCalls++;
          final auth = request.headers['authorization'];
          if (auth == 'Bearer old') {
            return _json({'ok': false, 'error': 'unauthorized'}, 401);
          }
          return _json({'ok': true, 'role': 'friend', 'username': 'friend1'}, 200);
        }
        fail('unexpected path ${request.url.path}');
      }),
    );
    client.accessToken = 'old';
    client.refreshCallback = () async {
      client.accessToken = 'new';
      return true;
    };

    final me = await client.me();
    expect(me.username, 'friend1');
    expect(meCalls, 2);
  });

  test('does not retry more than once', () async {
    var calls = 0;
    final client = ApiClient(
      httpClient: MockClient((_) async {
        calls++;
        return _json({'ok': false, 'error': 'unauthorized'}, 401);
      }),
    );
    client.accessToken = 'old';
    client.refreshCallback = () async => true;

    await expectLater(client.me(), throwsA(isA<ApiException>()));
    expect(calls, 2);
  });

  test('network failure becomes network_error', () async {
    final client = ApiClient(
      httpClient: MockClient((_) async {
        throw http.ClientException('offline');
      }),
    );
    await expectLater(
      client.health(),
      throwsA(isA<ApiException>()
          .having((e) => e.code, 'code', 'network_error')),
    );
  });

  test('refuses HTTP until the user explicitly accepts the risk', () async {
    final client = ApiClient(
      httpClient: MockClient((_) async => _json({'ok': true}, 200)),
      baseUrl: 'http://vn-hn.cldcode.host:23952',
    );
    await expectLater(
      client.login('friend1', 'pw'),
      throwsA(isA<ApiException>()
          .having((e) => e.code, 'code', 'insecure_transport')
          .having((e) => e.isInsecureTransport, 'isInsecureTransport', isTrue)),
    );
  });

  test('HTTP works after explicit risk confirmation', () async {
    final seen = <Uri>[];
    final client = ApiClient(
      httpClient: MockClient((request) async {
        seen.add(request.url);
        return _json({'ok': true, 'service': 'tiktunnel-control'}, 200);
      }),
      config: ServerConfig.parse('http://vn-hn.cldcode.host:23952')
          .copyWith(httpRiskAccepted: true),
    );

    final health = await client.health();

    expect(health['service'], 'tiktunnel-control');
    expect(seen.single.scheme, 'http');
    expect(seen.single.host, 'vn-hn.cldcode.host');
  });

  test('every module shares the configured base path', () async {
    final paths = <String>[];
    final client = ApiClient(
      httpClient: MockClient((request) async {
        paths.add(request.url.path);
        if (request.url.path.endsWith('/login')) {
          return _json({
            'ok': true,
            'access_token': 'a',
            'refresh_token': 'r',
            'role': 'friend',
            'expires_in': 60,
          }, 200);
        }
        if (request.url.path.endsWith('/live')) {
          return _json({'ok': true, 'active': false}, 200);
        }
        if (request.url.path.endsWith('/ping')) {
          return _json({'ok': true}, 200);
        }
        if (request.url.path.endsWith('/register')) {
          return _json({'ok': true}, 200);
        }
        return _json({'ok': true, 'service': 'tiktunnel-control'}, 200);
      }),
      config: ServerConfig.parse('https://secure.example.com:8443/api/v1'),
    );

    await client.health();
    await client.login('u', 'p');
    await client.me();
    await client.live();
    await client.ping();
    await client.registerDevice(
      id: 'device-0001',
      name: 'TikFlow iOS',
      platform: 'ios',
      kind: 'mobile',
      agentHash: 'abc123',
      clientVersion: '1.0.0',
    );

    expect(
      paths,
      [
        '/api/v1/health',
        '/api/v1/api/tikfl/login',
        '/api/v1/api/auth/me',
        '/api/v1/api/friend/live',
        '/api/v1/api/net/ping',
        '/api/v1/api/friend/devices/register',
      ],
    );
  });

  test('a TLS failure keeps the HTTPS configuration', () async {
    final client = ApiClient(
      httpClient: MockClient((_) async => throw HandshakeException('bad cert')),
      config: ServerConfig.parse('https://secure.example.com:8443'),
    );

    await expectLater(
      client.health(),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'tls_failure')),
    );
    expect(client.config.isHttps, isTrue);
  });

  test('distinguishes DNS, TCP and TLS failures', () async {
    Future<ApiException> failureFor(String message) async {
      final client = ApiClient(
        httpClient: MockClient((_) async {
          throw http.ClientException(message);
        }),
      );
      try {
        await client.health();
      } on ApiException catch (error) {
        return error;
      }
      throw StateError('expected ApiException');
    }

    final dns = await failureFor('Failed host lookup: vn-hn.cldcode.host');
    expect(dns.code, 'dns_failure');
    expect(dns.userMessage, contains('DNS'));

    final tcp = await failureFor('Connection refused');
    expect(tcp.code, 'connection_failed');
    expect(tcp.userMessage, contains('TCP'));

    final tls = await failureFor('SSL handshake failed: bad certificate');
    expect(tls.code, 'tls_failure');
    expect(tls.userMessage, contains('TLS'));
  });

  test('maps HTTP status codes and invalid JSON separately', () async {
    Future<ApiException> failure(http.Response response) async {
      final client = ApiClient(httpClient: MockClient((_) async => response));
      try {
        await client.health();
      } on ApiException catch (error) {
        return error;
      }
      throw StateError('expected ApiException');
    }

    expect((await failure(_json({'ok': false}, 403))).code, 'http_403');
    expect((await failure(_json({'ok': false}, 404))).code, 'http_404');
    final server = await failure(_json({'ok': false}, 500));
    expect(server.code, 'server_error');
    expect(server.userMessage, contains('500'));
    expect(
      (await failure(http.Response('not json', 200))).code,
      'invalid_json',
    );
  });
}
