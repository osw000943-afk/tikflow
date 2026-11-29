import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/app_config.dart';
import '../core/tikflow_log.dart';
import 'api_client.dart';
import 'api_exception.dart';
import 'server_config.dart';
import 'server_config_store.dart';
import 'websocket_client.dart';

/// Owns the active server configuration and fans it out to every networking
/// client. A saved choice is restored verbatim: the app never upgrades HTTP to
/// HTTPS, and never downgrades HTTPS to HTTP on a TLS error.
class ServerSettingsController extends ChangeNotifier {
  ServerSettingsController({
    required this.store,
    required this.api,
    required this.webSocket,
    ServerConfig? initialConfig,
  }) : _config = initialConfig ?? ServerConfig.defaults {
    api.onTokenChanged = (token) => webSocket.accessToken = token;
    webSocket.accessToken = api.accessToken;
    _apply();
  }

  final ServerConfigStore store;
  final ApiClient api;
  final WebSocketClient webSocket;

  ServerConfig _config;
  String? _error;
  bool _disposed = false;

  ServerConfig get config => _config;
  String? get error => _error;
  bool get isHttp => _config.isHttp;
  bool get isHttps => _config.isHttps;
  String get protocolLabel => _config.protocolLabel;
  String get baseUrl => _config.baseUrl;
  String get webSocketUrl => _config.webSocketUri('/ws').toString();
  List<String> get atsHttpDomains => AppConfig.atsHttpDomains;

  void clearError() {
    if (_error == null) return;
    _error = null;
    _notify();
  }

  /// Re-reads a persisted configuration. Used after a hot restart only; the
  /// normal startup path passes the already-loaded value to the constructor.
  Future<void> load() async {
    final saved = await store.read();
    if (saved == null) return;
    TikFlowLog.config('restored ${saved.protocolLabel} host=${saved.host} port=${saved.effectivePort}');
    _config = saved;
    _apply();
    _error = null;
    _notify();
  }

  /// Validates, persists and activates a new configuration.
  ///
  /// Returns `true` when the endpoint changed, meaning any cached tokens belong
  /// to the previous server and the session must be discarded.
  Future<bool> apply(ServerConfig next) async {
    TikFlowLog.config(
      'apply ${next.protocolLabel} host=${next.host} port=${next.effectivePort} basePath=${next.basePath}',
    );
    _validate(next);
    await store.write(next);
    final requiresReauth = !next.isSameEndpoint(_config);
    _config = next;
    _apply();
    _error = null;
    _notify();
    return requiresReauth;
  }

  void _validate(ServerConfig next) {
    if (next.isHttp && !next.httpRiskAccepted) {
      throw const ApiException(code: 'insecure_transport');
    }
    if (!next.isAtsHttpHostAllowed(AppConfig.atsHttpDomains)) {
      throw const ApiException(code: 'http_host_not_allowed');
    }
  }

  void _apply() {
    api.config = _config;
    webSocket.config = _config;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    api.onTokenChanged = null;
    unawaited(webSocket.close());
    super.dispose();
  }
}
