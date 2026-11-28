import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tikflow/auth/session_manager.dart';
import 'package:tikflow/auth/token_store.dart';
import 'package:tikflow/networking/api_client.dart';

http.Response _json(Object body, int status) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

Map<String, dynamic> _loginBody({
  String access = 'access',
  String refresh = 'refresh',
  String role = 'friend',
}) =>
    {
      'ok': true,
      'role': role,
      'access_token': access,
      'refresh_token': refresh,
      'expires_in': 3600,
      'user': {
        'username': 'friend1',
        'display_name': 'Friend 1',
        'role': role,
      },
    };

void main() {
  test('login persists a friend session', () async {
    final store = InMemoryTokenStore();
    final api = ApiClient(
      httpClient: MockClient((_) async => _json(_loginBody(), 200)),
    );
    final manager = SessionManager(api: api, store: store);

    final ok = await manager.login('friend1', 'pw');

    expect(ok, isTrue);
    expect(manager.status, AuthStatus.authenticated);
    expect(manager.session?.user.username, 'friend1');
    expect((await store.read())?.accessToken, 'access');
  });

  test('rejects non-friend roles', () async {
    final store = InMemoryTokenStore();
    final api = ApiClient(
      httpClient: MockClient(
          (_) async => _json(_loginBody(role: 'admin'), 200)),
    );
    final manager = SessionManager(api: api, store: store);

    final ok = await manager.login('admin', 'pw');

    expect(ok, isFalse);
    expect(manager.status, isNot(AuthStatus.authenticated));
    expect(manager.errorMessage, contains('quyền'));
  });

  test('bootstrap restores a stored session', () async {
    final store = InMemoryTokenStore();
    await store.write(StoredSession(
      accessToken: 'access',
      refreshToken: 'refresh',
      expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
      role: 'friend',
      username: 'friend1',
      displayName: 'Friend 1',
    ));
    final api = ApiClient(
      httpClient: MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer access');
        return _json({
          'ok': true,
          'role': 'friend',
          'username': 'friend1',
          'display_name': 'Friend 1',
        }, 200);
      }),
    );
    final manager = SessionManager(api: api, store: store);

    await manager.bootstrap();

    expect(manager.status, AuthStatus.authenticated);
    expect(manager.session?.accessToken, 'access');
  });

  test('bootstrap rotates an expired access token', () async {
    final store = InMemoryTokenStore();
    await store.write(StoredSession(
      accessToken: 'old',
      refreshToken: 'refresh-old',
      expiresAt: DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
      role: 'friend',
      username: 'friend1',
      displayName: 'Friend 1',
    ));

    final api = ApiClient(
      httpClient: MockClient((request) async {
        if (request.url.path == '/api/auth/refresh') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['refresh_token'], 'refresh-old');
          return _json(_loginBody(access: 'new', refresh: 'refresh-new'), 200);
        }
        if (request.url.path == '/api/auth/me') {
          if (request.headers['authorization'] == 'Bearer old') {
            return _json({'ok': false, 'error': 'unauthorized'}, 401);
          }
          return _json({
            'ok': true,
            'role': 'friend',
            'username': 'friend1',
            'display_name': 'Friend 1',
          }, 200);
        }
        return _json({'ok': false, 'error': 'not_found'}, 404);
      }),
    );
    final manager = SessionManager(api: api, store: store);

    await manager.bootstrap();

    expect(manager.status, AuthStatus.authenticated);
    expect(manager.session?.accessToken, 'new');
    expect((await store.read())?.refreshToken, 'refresh-new');
  });

  test('bootstrap logs out when refresh is revoked', () async {
    final store = InMemoryTokenStore();
    await store.write(StoredSession(
      accessToken: 'old',
      refreshToken: 'revoked',
      expiresAt: DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
      role: 'friend',
      username: 'friend1',
      displayName: 'Friend 1',
    ));

    final api = ApiClient(
      httpClient: MockClient((request) async {
        if (request.url.path == '/api/auth/refresh') {
          return _json({'ok': false, 'error': 'invalid_refresh'}, 401);
        }
        return _json({'ok': false, 'error': 'unauthorized'}, 401);
      }),
    );
    final manager = SessionManager(api: api, store: store);

    await manager.bootstrap();

    expect(manager.status, AuthStatus.unauthenticated);
    expect(await store.read(), isNull);
  });

  test('logout clears local tokens', () async {
    final store = InMemoryTokenStore();
    final api = ApiClient(
      httpClient: MockClient((request) async {
        if (request.url.path == '/api/tikfl/login') {
          return _json(_loginBody(), 200);
        }
        return _json({'ok': true}, 200);
      }),
    );
    final manager = SessionManager(api: api, store: store);
    await manager.login('friend1', 'pw');

    await manager.logout();

    expect(manager.status, AuthStatus.unauthenticated);
    expect(manager.session, isNull);
    expect(await store.read(), isNull);
  });
}
