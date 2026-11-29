import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tikflow/networking/api_exception.dart';
import 'package:tikflow/networking/server_config.dart';
import 'package:tikflow/networking/websocket_client.dart';

class FakeWebSocketTransport implements WebSocketTransport {
  final List<Uri> uris = <Uri>[];
  final List<Map<String, String>> headers = <Map<String, String>>[];
  final StreamController<dynamic> _incoming =
      StreamController<dynamic>.broadcast();
  final List<String> sent = <String>[];
  Duration? heartbeat;
  bool open = false;
  bool _closedIncoming = false;
  Future<void> Function()? onConnect;

  @override
  Future<void> connect(
      Uri uri, Map<String, String> headers, Duration timeout) async {
    uris.add(uri);
    this.headers.add(Map<String, String>.from(headers));
    open = true;
    final hook = onConnect;
    if (hook != null) await hook();
  }

  @override
  Stream<dynamic> get incoming => _incoming.stream;

  @override
  bool get isOpen => open;

  @override
  void send(String data) => sent.add(data);

  @override
  void setHeartbeat(Duration interval) => heartbeat = interval;

  @override
  Future<void> close() async {
    open = false;
  }

  void emit(String message) => _incoming.add(message);

  void dropConnection() {
    if (_closedIncoming) return;
    _closedIncoming = true;
    open = false;
    _incoming.close();
  }
}

class SlowTransport implements WebSocketTransport {
  @override
  Future<void> connect(
      Uri uri, Map<String, String> headers, Duration timeout) async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }

  @override
  Stream<dynamic> get incoming => Stream<dynamic>.empty();

  @override
  bool get isOpen => false;

  @override
  void send(String data) {}

  @override
  void setHeartbeat(Duration interval) {}

  @override
  Future<void> close() async {}
}

void main() {
  final https = ServerConfig.parse('https://vn-hn.cldcode.host:23952');
  final http = ServerConfig.parse('http://vn-hn.cldcode.host:23952')
      .copyWith(httpRiskAccepted: true);

  test('HTTPS uses wss and adds the bearer token', () async {
    final transport = FakeWebSocketTransport();
    final client = WebSocketClient(transport: transport, config: https);
    client.accessToken = 'secret-token';

    await client.connect(path: '/vpn');

    expect(transport.uris.single.toString(),
        'wss://vn-hn.cldcode.host:23952/vpn');
    expect(transport.headers.single['authorization'], 'Bearer secret-token');
    expect(transport.heartbeat, const Duration(seconds: 25));
    await client.close();
  });

  test('HTTP uses ws, never wss', () async {
    final transport = FakeWebSocketTransport();
    final client = WebSocketClient(transport: transport, config: http);

    await client.connect();

    expect(transport.uris.single.scheme, 'ws');
    expect(transport.uris.single.toString(),
        'ws://vn-hn.cldcode.host:23952/ws');
    expect(transport.headers.single.containsKey('authorization'), isFalse);
    await client.close();
  });

  test('HTTP without risk confirmation never opens a socket', () async {
    final transport = FakeWebSocketTransport();
    final client = WebSocketClient(
      transport: transport,
      config: ServerConfig.parse('http://vn-hn.cldcode.host:23952'),
    );

    await expectLater(
      client.connect(),
      throwsA(isA<ApiException>()
          .having((e) => e.code, 'code', 'insecure_transport')),
    );
    expect(transport.uris, isEmpty);
    await client.close();
  });

  test('messages and sends are forwarded through the shared transport',
      () async {
    final transport = FakeWebSocketTransport();
    final client = WebSocketClient(transport: transport, config: https);
    await client.connect();

    final received = <String>[];
    final subscription = client.messages.listen(received.add);
    transport.emit('{"ok":true}');
    await Future<void>.delayed(Duration.zero);
    client.send('ping');

    expect(received, ['{"ok":true}']);
    expect(transport.sent, ['ping']);
    await subscription.cancel();
    await client.close();
  });

  test('handshake timeout becomes a typed timeout error', () async {
    final client = WebSocketClient(
      transport: SlowTransport(),
      config: https,
      connectTimeout: const Duration(milliseconds: 1),
    );

    await expectLater(
      client.connect(),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'timeout')),
    );
    await client.close();
  });

  test('reconnects after the socket drops and stops after explicit close',
      () async {
    final transport = FakeWebSocketTransport();
    final client = WebSocketClient(
      transport: transport,
      config: https,
      reconnectBaseDelay: const Duration(milliseconds: 20),
    );

    await client.connect();
    expect(transport.uris.length, 1);

    transport.dropConnection();
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(client.reconnectAttempt, 1);

    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(transport.uris.length, 2);

    await client.close();
    transport.dropConnection();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(transport.uris.length, 2);
  });
}
