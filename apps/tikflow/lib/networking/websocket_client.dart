import 'dart:async';
import 'dart:io';

import '../core/app_config.dart';
import 'api_exception.dart';
import 'network_errors.dart';
import 'server_config.dart';

/// Minimal socket boundary so handshake, authentication, heartbeat and
/// reconnect logic can be tested without a live server.
abstract class WebSocketTransport {
  Future<void> connect(Uri uri, Map<String, String> headers, Duration timeout);

  Stream<dynamic> get incoming;

  bool get isOpen;

  void send(String data);

  void setHeartbeat(Duration interval);

  Future<void> close();
}

class IoWebSocketTransport implements WebSocketTransport {
  WebSocket? _socket;
  Duration? _heartbeat;

  @override
  Future<void> connect(
      Uri uri, Map<String, String> headers, Duration timeout) async {
    final socket =
        await WebSocket.connect(uri.toString(), headers: headers).timeout(timeout);
    _socket = socket;
    final heartbeat = _heartbeat;
    if (heartbeat != null) socket.pingInterval = heartbeat;
  }

  @override
  Stream<dynamic> get incoming =>
      _socket?.asBroadcastStream() ?? Stream<dynamic>.empty();

  @override
  bool get isOpen => _socket != null;

  @override
  void send(String data) {
    final socket = _socket;
    if (socket == null) {
      throw const ApiException(code: 'connection_failed');
    }
    socket.add(data);
  }

  @override
  void setHeartbeat(Duration interval) {
    _heartbeat = interval;
    _socket?.pingInterval = interval;
  }

  @override
  Future<void> close() async {
    final socket = _socket;
    _socket = null;
    if (socket != null) await socket.close();
  }
}

/// Control-channel WebSocket client.
///
/// The scheme is derived from the shared [ServerConfig]: HTTP -> `ws`, HTTPS ->
/// `wss`. Nothing here can force WSS for an HTTP server. Bearer authentication,
/// heartbeat, timeout and bounded reconnect are handled in one place, and no
/// token or URL is ever logged.
class WebSocketClient {
  WebSocketClient({
    WebSocketTransport? transport,
    ServerConfig? config,
    Duration? heartbeatInterval,
    Duration? connectTimeout,
    Duration? reconnectBaseDelay,
  })  : _transport = transport ?? IoWebSocketTransport(),
        _config = config ?? ServerConfig.defaults,
        _heartbeatInterval = heartbeatInterval ?? const Duration(seconds: 25),
        _connectTimeout = connectTimeout ?? AppConfig.connectTimeout,
        _reconnectBaseDelay = reconnectBaseDelay ?? const Duration(seconds: 1);

  final WebSocketTransport _transport;
  final Duration _heartbeatInterval;
  final Duration _connectTimeout;
  final Duration _reconnectBaseDelay;
  final StreamController<String> _messages = StreamController<String>.broadcast();

  ServerConfig _config;
  String? _accessToken;
  StreamSubscription<dynamic>? _subscription;
  Timer? _reconnectTimer;
  String _path = '/ws';
  Map<String, String>? _query;
  int _attempt = 0;
  bool _closeRequested = false;
  bool _connecting = false;

  ServerConfig get config => _config;
  set config(ServerConfig value) => _config = value;

  String? get accessToken => _accessToken;
  set accessToken(String? value) => _accessToken = value;

  bool get isConnected => _transport.isOpen;
  int get reconnectAttempt => _attempt;
  Stream<String> get messages => _messages.stream;

  Map<String, String> _headers() {
    final headers = <String, String>{'accept': 'application/json'};
    final token = _accessToken;
    if (token != null && token.isNotEmpty) {
      headers['authorization'] = 'Bearer $token';
    }
    return headers;
  }

  void _assertTransportAllowed() {
    if (_config.isHttp) {
      if (!_config.httpRiskAccepted) {
        throw const ApiException(code: 'insecure_transport');
      }
      if (!_config.isAtsHttpHostAllowed(AppConfig.atsHttpDomains)) {
        throw const ApiException(code: 'http_host_not_allowed');
      }
    }
  }

  Future<void> connect({
    String path = '/ws',
    Map<String, String>? query,
  }) async {
    _assertTransportAllowed();
    if (_connecting || _transport.isOpen) return;
    _closeRequested = false;
    _path = path;
    _query = query;
    _connecting = true;
    try {
      await _transport
          .connect(
            _config.webSocketUri(path, query),
            _headers(),
            _connectTimeout,
          )
          .timeout(_connectTimeout);
      _transport.setHeartbeat(_heartbeatInterval);
      _attempt = 0;
      _subscription = _transport.incoming.listen(
        (event) {
          if (event is String && !_messages.isClosed) _messages.add(event);
        },
        onError: (Object error, StackTrace stackTrace) => _onDisconnected(),
        onDone: _onDisconnected,
      );
    } on TimeoutException {
      _onDisconnected();
      throw classifyTimeout();
    } catch (error) {
      _onDisconnected();
      throw classifyNetworkFailure(error);
    } finally {
      _connecting = false;
    }
  }

  void send(String data) => _transport.send(data);

  void _onDisconnected() {
    _subscription?.cancel();
    _subscription = null;
    if (_closeRequested) return;
    _attempt++;
    if (_attempt > 5) return;
    _reconnectTimer?.cancel();
    final multiplier =
        _attempt == 1 ? 1 : (_attempt > 4 ? 30 : 1 << (_attempt - 1));
    final delay = Duration(
      milliseconds: _reconnectBaseDelay.inMilliseconds * multiplier,
    );
    _reconnectTimer = Timer(delay, () {
      unawaited(_reconnect());
    });
  }

  Future<void> _reconnect() async {
    if (_closeRequested || _transport.isOpen || _connecting) return;
    try {
      await connect(path: _path, query: _query);
    } catch (_) {
      // _onDisconnected has already scheduled the next bounded attempt.
    }
  }

  Future<void> close() async {
    _closeRequested = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _subscription?.cancel();
    _subscription = null;
    await _transport.close();
    if (!_messages.isClosed) await _messages.close();
  }
}
