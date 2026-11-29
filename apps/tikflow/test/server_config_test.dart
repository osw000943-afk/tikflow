import 'package:flutter_test/flutter_test.dart';
import 'package:tikflow/networking/api_exception.dart';
import 'package:tikflow/networking/server_config.dart';

void main() {
  group('ServerConfig parsing', () {
    test('accepts HTTP with host, port and base path', () {
      final config =
          ServerConfig.parse('http://vn-hn.cldcode.host:23952/api/v1/');
      expect(config.scheme, ApiScheme.http);
      expect(config.host, 'vn-hn.cldcode.host');
      expect(config.port, 23952);
      expect(config.basePath, '/api/v1');
      expect(config.baseUrl, 'http://vn-hn.cldcode.host:23952/api/v1');
      expect(config.protocolLabel, 'HTTP');
      expect(config.effectivePort, 23952);
    });

    test('accepts HTTPS with an explicit port', () {
      final config = ServerConfig.parse('https://secure.example.com:8443');
      expect(config.scheme, ApiScheme.https);
      expect(config.isHttps, isTrue);
      expect(config.port, 8443);
      expect(config.basePath, '');
      expect(config.effectivePort, 8443);
    });

    test('accepts a hostname without a port', () {
      final config = ServerConfig.parse('https://secure.example.com');
      expect(config.port, isNull);
      expect(config.effectivePort, 443);
      expect(config.baseUrl, 'https://secure.example.com');
    });

    test('rejects unsupported schemes, userinfo, query and fragment', () {
      for (final raw in [
        'ftp://host:21',
        'file:///tmp/x',
        'http://user@host:80',
        'https://host:443?x=1',
        'https://host:443#part',
        'not a url',
        '',
      ]) {
        expect(
          () => ServerConfig.parse(raw),
          throwsA(isA<ApiException>()
              .having((e) => e.code, 'code', 'invalid_server_url')),
          reason: raw,
        );
      }
    });

    test('rejects an out-of-range port', () {
      expect(
        () => ServerConfig.parse('https://host:70000'),
        throwsA(isA<ApiException>()),
      );
    });

    test('normalizes base path', () {
      final config = ServerConfig(
        scheme: ApiScheme.https,
        host: 'host',
        basePath: 'api',
      );
      expect(config.basePath, '/api');
      expect(config.uri('/health').path, '/api/health');
      expect(config.uri('health').path, '/api/health');
    });
  });

  group('shared URI derivation', () {
    test('HTTP maps to ws and HTTPS maps to wss', () {
      final http = ServerConfig.parse('http://host:23952/api');
      final https = ServerConfig.parse('https://host:23952/api');

      expect(http.webSocketUri('/vpn').toString(), 'ws://host:23952/api/vpn');
      expect(
          https.webSocketUri('/vpn').toString(), 'wss://host:23952/api/vpn');
      expect(
        http.webSocketUri('/vpn', {'token': 'x'}).queryParameters,
        {'token': 'x'},
      );
    });

    test('all endpoints keep the configured base path', () {
      final config = ServerConfig.parse('https://host:9000/base');
      expect(config.uri('/api/tikfl/login').path, '/base/api/tikfl/login');
      expect(config.uri('/api/net/ping').path, '/base/api/net/ping');
      expect(config.uri('/health').path, '/base/health');
    });

    test('ATS allowlist is host-scoped and exact', () {
      final http = ServerConfig.parse('http://vn-hn.cldcode.host:23952');
      final other = ServerConfig.parse('http://other.example.com:23952');
      final https = ServerConfig.parse('https://other.example.com:23952');
      const allowed = ['vn-hn.cldcode.host'];

      expect(http.isAtsHttpHostAllowed(allowed), isTrue);
      expect(other.isAtsHttpHostAllowed(allowed), isFalse);
      expect(https.isAtsHttpHostAllowed(allowed), isTrue);
    });
  });

  group('persistence shape', () {
    test('toJson/fromJson round-trips all fields including the risk flag', () {
      final original = ServerConfig(
        scheme: ApiScheme.http,
        host: 'vn-hn.cldcode.host',
        port: 23952,
        basePath: '/api',
        httpRiskAccepted: true,
      );
      final restored = ServerConfig.fromJson(original.toJson());
      expect(restored, original);
    });

    test('changing the endpoint is detected', () {
      final a = ServerConfig.parse('https://host:443/api');
      final b = ServerConfig.parse('http://host:443/api');
      final same = a.copyWith(httpRiskAccepted: true);
      expect(a.isSameEndpoint(b), isFalse);
      expect(a.isSameEndpoint(same), isTrue);
    });
  });
}
