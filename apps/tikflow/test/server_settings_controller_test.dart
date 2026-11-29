import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tikflow/networking/api_client.dart';
import 'package:tikflow/networking/api_exception.dart';
import 'package:tikflow/networking/server_config.dart';
import 'package:tikflow/networking/server_config_store.dart';
import 'package:tikflow/networking/server_settings_controller.dart';
import 'package:tikflow/networking/websocket_client.dart';

class FakeWebSocketTransport implements WebSocketTransport {
  final List<Uri> uris = <Uri>[];
  final List<Map<String, String>> headers = <Map<String, String>>[];
  final StreamController<dynamic> _incoming =
      StreamController<dynamic>.broadcast();
  Duration? heartbeat;
  bool open = false;

  @override
  Future<void> connect(
      Uri uri, Map<String, String> headers, Duration timeout) async {
    uris.add(uri);
    this.headers.add(Map<String, String>.from(headers));
    open = true;
  }

  @override
  Stream<dynamic> get incoming => _incoming.stream;

  @override
  bool get isOpen => open;

  @override
  void send(String data) {}

  @override
  void setHeartbeat(Duration interval) => heartbeat = interval;

  @override
  Future<void> close() async {
    open = false;
  }
}

void main() {
  late InMemoryServerConfigStore store;
  late ApiClient api;
  late FakeWebSocketTransport transport;
  late WebSocketClient webSocket;
  late ServerSettingsController controller;

  setUp(() {
    store = InMemoryServerConfigStore();
    api = ApiClient(
      httpClient: MockClient((_) async => http.Response('{}', 200)),
    );
    transport = FakeWebSocketTransport();
    webSocket = WebSocketClient(transport: transport);
    controller = ServerSettingsController(
      store: store,
      api: api,
      webSocket: webSocket,
    );
  });

  tearDown(() {
    controller.dispose();
    api.close();
  });

  test('saved HTTP config is restored verbatim, without a scheme change',
      () async {
    final saved = ServerConfig.parse('http://vn-hn.cldcode.host:23952')
        .copyWith(httpRiskAccepted: true);
    await store.write(saved);

    await controller.load();

    expect(controller.config, saved);
    expect(controller.isHttp, isTrue);
    expect(controller.protocolLabel, 'HTTP');
    expect(api.config, saved);
    expect(webSocket.config, saved);
  });

  test('apply persists and re-points both clients', () async {
    final next = ServerConfig.parse('http://vn-hn.cldcode.host:23952/base')
        .copyWith(httpRiskAccepted: true);

    final requiresReauth = await controller.apply(next);

    expect(requiresReauth, isTrue);
    expect(await store.read(), next);
    expect(api.config, next);
    expect(webSocket.config, next);
    expect(controller.baseUrl, next.baseUrl);
  });

  test('HTTP without explicit risk acceptance is refused and not persisted',
      () async {
    final next = ServerConfig.parse('http://vn-hn.cldcode.host:23952');

    await expectLater(
      controller.apply(next),
      throwsA(isA<ApiException>()
          .having((e) => e.code, 'code', 'insecure_transport')),
    );
    expect(await store.read(), isNull);
    expect(api.config.isHttps, isTrue);
  });

  test('HTTP to a host without an ATS exception is refused', () async {
    final next = ServerConfig.parse('http://other.example.com:8080')
        .copyWith(httpRiskAccepted: true);

    await expectLater(
      controller.apply(next),
      throwsA(isA<ApiException>()
          .having((e) => e.code, 'code', 'http_host_not_allowed')),
    );
    expect(await store.read(), isNull);
  });

  test('changing only the risk flag does not invalidate the session', () async {
    final base = ServerConfig.parse('https://host:443');
    await controller.apply(base);
    final accepted = base.copyWith(httpRiskAccepted: true);

    final requiresReauth = await controller.apply(accepted);

    expect(requiresReauth, isFalse);
  });

  test('token rotation is shared with the WebSocket client', () {
    api.accessToken = 'rotated-token';
    expect(webSocket.accessToken, 'rotated-token');
  });

  test('TLS failure never downgrades the saved scheme', () async {
    final failing = ApiClient(
      httpClient: MockClient((_) async => throw HandshakeException('bad cert')),
      config: ServerConfig.defaults,
    );

    await expectLater(
      failing.health(),
      throwsA(isA<ApiException>()
          .having((e) => e.code, 'code', 'tls_failure')
          .having((e) => e.isTlsFailure, 'isTlsFailure', isTrue)),
    );
    expect(controller.config.isHttps, isTrue);
    failing.close();
  });
}
