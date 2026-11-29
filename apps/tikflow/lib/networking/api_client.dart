import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart' as io_client;

import '../core/app_config.dart';
import '../core/tikflow_log.dart';
import '../models/auth_models.dart';
import '../models/metrics_models.dart';
import '../models/vpn_models.dart';
import 'api_exception.dart';
import 'network_errors.dart';
import 'server_config.dart';

/// Thin, typed HTTP client for the TikTunnel control API.
///
/// - Reuses one [http.Client] for keep-alive.
/// - Adds `Authorization: Bearer` for authenticated calls.
/// - Retries exactly once after a successful token refresh on `401`.
/// - Never logs tokens, passwords, UUIDs, URIs or response bodies.
class ApiClient {
  ApiClient({
    http.Client? httpClient,
    String? baseUrl,
    ServerConfig? config,
  })  : _httpClient = httpClient ?? _createHttpClient(),
        _config = config ??
            (baseUrl == null ? ServerConfig.defaults : ServerConfig.parse(baseUrl));

  static http.Client _createHttpClient() {
    if (!AppConfig.allowUntrustedTls) return http.Client();

    // TODO: Xóa bỏ khi lên Production — chỉ dùng cho backend tự ký lúc dev.
    // Chỉ có thể bật bằng --dart-define=TIKFLOW_DEV_ALLOW_UNTRUSTED_TLS=true
    // và bị kReleaseMode chặn trong bản Release.
    final client = HttpClient()
      ..badCertificateCallback =
          (X509Certificate cert, String host, int port) => true;
    TikFlowLog.api('WARNING: dev-only TLS certificate verification disabled');
    return io_client.IOClient(client);
  }

  final http.Client _httpClient;
  ServerConfig _config;

  /// The single base URL shared by every API module. The settings controller
  /// re-points all requests through this property without recreating services.
  ServerConfig get config => _config;
  set config(ServerConfig value) => _config = value;

  String? _accessToken;

  String? get accessToken => _accessToken;
  set accessToken(String? value) {
    _accessToken = value;
    onTokenChanged?.call(value);
  }

  /// Notified whenever the bearer token changes, so the WebSocket client can
  /// authenticate with the same rotated token.
  void Function(String? token)? onTokenChanged;

  /// Invoked on a `401` for an authenticated request. Must return `true` when
  /// new tokens were stored (the client then retries once).
  Future<bool> Function()? refreshCallback;

  void close() => _httpClient.close();

  Uri _uri(String path, [Map<String, String>? query]) =>
      _config.uri(path, query);

  /// HTTPS is always used with full system certificate validation. HTTP is
  /// permitted only after explicit user confirmation and only for a hostname
  /// that has a matching ATS exception baked into the app bundle. A TLS error
  /// never triggers a scheme downgrade.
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

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool auth = true,
    bool allowRefresh = true,
  }) async {
    _assertTransportAllowed();

    final uri = _uri(path, query);
    TikFlowLog.api('$method ${uri.path} scheme=${uri.scheme} auth=$auth');
    final request = http.Request(method, uri);
    request.headers['accept'] = 'application/json';
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    if (auth && accessToken != null && accessToken!.isNotEmpty) {
      request.headers['authorization'] = 'Bearer $accessToken';
    }

    late http.Response response;
    try {
      final streamed = await _httpClient
          .send(request)
          .timeout(AppConfig.requestTimeout);
      response = await http.Response.fromStream(streamed)
          .timeout(AppConfig.requestTimeout);
    } on TimeoutException {
      TikFlowLog.api('failure code=timeout');
      throw classifyTimeout();
    } catch (error) {
      final failure = classifyNetworkFailure(error);
      TikFlowLog.api('failure code=${failure.code}');
      throw failure;
    }

    if (response.statusCode == 401 && auth && allowRefresh) {
      final refresher = refreshCallback;
      if (refresher != null) {
        final refreshed = await refresher();
        if (refreshed) {
          return _request(
            method,
            path,
            body: body,
            query: query,
            auth: auth,
            allowRefresh: false,
          );
        }
      }
    }

    return _decode(response);
  }

  Map<String, dynamic> _decode(http.Response response) {
    Map<String, dynamic>? json;
    var malformedJson = false;
    if (response.bodyBytes.isNotEmpty) {
      try {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map) {
          json = decoded.cast<String, dynamic>();
        } else {
          malformedJson = true;
        }
      } catch (_) {
        malformedJson = true;
      }
    }

    int? statusCode;
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (json == null) {
        throw ApiException(
          code: malformedJson ? 'invalid_json' : 'invalid_response',
          statusCode: response.statusCode,
        );
      }
      if (json['ok'] == false) {
        throw ApiException(
          code: json['error']?.toString() ?? 'server_error',
          statusCode: response.statusCode,
        );
      }
      return json;
    }

    statusCode = response.statusCode;
    final code = json?['error']?.toString() ?? _statusCode(statusCode);
    throw ApiException(
      code: code,
      statusCode: statusCode,
      detail: malformedJson ? 'invalid_json' : null,
    );
  }

  String _statusCode(int status) {
    switch (status) {
      case 401:
        return 'http_401';
      case 403:
        return 'http_403';
      case 404:
        return 'http_404';
      default:
        if (status >= 500) return 'server_error';
        return 'http_$status';
    }
  }

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> body, {
    bool auth = true,
    bool allowRefresh = true,
  }) =>
      _request('POST', path,
          body: body, auth: auth, allowRefresh: allowRefresh);

  Future<Map<String, dynamic>> _get(
    String path, {
    Map<String, String>? query,
    bool auth = true,
  }) =>
      _request('GET', path, query: query, auth: auth);

  // --- Discovery -----------------------------------------------------------

  Future<Map<String, dynamic>> health() =>
      _request('GET', '/health', auth: false, allowRefresh: false);

  Future<Map<String, dynamic>> discovery() =>
      _request('GET', '/api', auth: false, allowRefresh: false);

  // --- Authentication ------------------------------------------------------

  Future<LoginResponse> login(String username, String password) async {
    final json = await _postJson(
      '/api/tikfl/login',
      {'username': username, 'password': password},
      auth: false,
      allowRefresh: false,
    );
    return LoginResponse.fromJson(json);
  }

  Future<MeResponse> me() async {
    final json = await _get('/api/auth/me');
    return MeResponse.fromJson(json);
  }

  Future<LoginResponse> refresh(String refreshToken) async {
    final json = await _postJson(
      '/api/auth/refresh',
      {'refresh_token': refreshToken},
      auth: false,
      allowRefresh: false,
    );
    return LoginResponse.fromJson(json);
  }

  Future<void> logout() async {
    await _postJson('/api/auth/logout', const {}, allowRefresh: false);
  }

  // --- VPN -----------------------------------------------------------------

  Future<VpnConfigResponse> vpnConfig({String? deviceId}) async {
    final json = await _get(
      '/api/vpn/config',
      query: deviceId == null ? null : {'device': deviceId},
    );
    return VpnConfigResponse.fromJson(json);
  }

  Future<VpnStatusResponse> vpnStatus() async {
    final json = await _get('/api/vpn/status');
    return VpnStatusResponse.fromJson(json);
  }

  Future<VpnMetricsResponse> vpnMetrics() async {
    final json = await _get('/api/vpn/metrics');
    return VpnMetricsResponse.fromJson(json);
  }

  Future<LiveStats> live() async {
    final json = await _get('/api/friend/live');
    return LiveStats.fromJson(json);
  }

  Future<FriendAccount> friendMe() async {
    final json = await _get('/api/friend/me');
    return FriendAccount.fromJson(json);
  }

  Future<void> registerDevice({
    required String id,
    required String name,
    required String platform,
    required String kind,
    required String agentHash,
    required String clientVersion,
  }) async {
    await _postJson('/api/friend/devices/register', {
      'id': id,
      'name': name,
      'platform': platform,
      'kind': kind,
      'agent_hash': agentHash,
      'client_version': clientVersion,
    });
  }

  // --- Network probes ------------------------------------------------------

  /// Measures round-trip time to the API (not VPN latency).
  Future<int?> ping() async {
    final stopwatch = Stopwatch()..start();
    try {
      await _get('/api/net/ping');
      stopwatch.stop();
      return stopwatch.elapsedMilliseconds;
    } catch (_) {
      stopwatch.stop();
      return null;
    }
  }

  /// Real download probe. Returns received bytes and elapsed time.
  Future<({int bytes, Duration elapsed})?> netDownload(int bytes) async {
    _assertTransportAllowed();
    final stopwatch = Stopwatch()..start();
    try {
      final request =
          http.Request('GET', _uri('/api/net/download', {'bytes': '$bytes'}));
      request.headers['accept'] = 'application/octet-stream';
      if (accessToken != null && accessToken!.isNotEmpty) {
        request.headers['authorization'] = 'Bearer $accessToken';
      }
      final streamed = await _httpClient
          .send(request)
          .timeout(AppConfig.requestTimeout);
      var received = 0;
      await for (final chunk in streamed.stream) {
        received += chunk.length;
      }
      stopwatch.stop();
      if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
        return null;
      }
      return (bytes: received, elapsed: stopwatch.elapsed);
    } catch (_) {
      return null;
    }
  }

  /// Real upload probe.
  Future<({int bytes, Duration elapsed})?> netUpload(int bytes) async {
    _assertTransportAllowed();
    final stopwatch = Stopwatch()..start();
    try {
      final request = http.Request('POST', _uri('/api/net/upload'));
      request.headers['content-type'] = 'application/octet-stream';
      if (accessToken != null && accessToken!.isNotEmpty) {
        request.headers['authorization'] = 'Bearer $accessToken';
      }
      request.bodyBytes = List<int>.filled(bytes, 0x5A);
      final streamed = await _httpClient
          .send(request)
          .timeout(AppConfig.requestTimeout);
      await streamed.stream.drain<void>();
      stopwatch.stop();
      if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
        return null;
      }
      return (bytes: bytes, elapsed: stopwatch.elapsed);
    } catch (_) {
      return null;
    }
  }
}
