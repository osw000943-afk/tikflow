import '../core/app_config.dart';
import 'api_exception.dart';

/// Transport scheme of the TikTunnel control API.
enum ApiScheme { http, https }

/// Single source of truth for the control API base URL.
///
/// Every networking component (REST, login, registration, metrics, probes and
/// WebSocket) derives its URIs from this value. Validation is strict so an
/// invalid or unexpected URL can never silently change the destination of a
/// request. No component is allowed to switch scheme on its own.
class ServerConfig {
  ServerConfig({
    required this.scheme,
    required String host,
    this.port,
    String basePath = '',
    this.httpRiskAccepted = false,
  })  : host = _normalizeHost(host),
        basePath = _normalizePath(basePath) {
    _validate();
  }

  final ApiScheme scheme;
  final String host;
  final int? port;
  final String basePath;

  /// Set only after the user explicitly acknowledges the HTTP risk. HTTP
  /// requests (including credential-bearing ones) are refused without it.
  final bool httpRiskAccepted;

  factory ServerConfig.parse(String raw) {
    final text = raw.trim();
    if (text.isEmpty) {
      throw const ApiException(
          code: 'invalid_server_url', detail: 'empty_url');
    }
    final uri = Uri.tryParse(text);
    if (uri == null || uri.host.isEmpty) {
      throw const ApiException(
          code: 'invalid_server_url', detail: 'unparseable_url');
    }
    if (uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment) {
      throw const ApiException(
          code: 'invalid_server_url', detail: 'userinfo_query_or_fragment');
    }
    late final ApiScheme scheme;
    switch (uri.scheme.toLowerCase()) {
      case 'http':
        scheme = ApiScheme.http;
        break;
      case 'https':
        scheme = ApiScheme.https;
        break;
      default:
        throw const ApiException(
            code: 'invalid_server_url', detail: 'unsupported_scheme');
    }

    return ServerConfig(
      scheme: scheme,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      basePath: uri.path,
    );
  }

  static ServerConfig get defaults => ServerConfig.parse(AppConfig.apiBaseUrl);

  int get effectivePort => port ?? (scheme == ApiScheme.https ? 443 : 80);

  bool get isHttps => scheme == ApiScheme.https;
  bool get isHttp => scheme == ApiScheme.http;

  String get protocolLabel => scheme.name.toUpperCase();

  String get authority =>
      port == null ? host : '$host:$port';

  Uri get baseUri => Uri.parse('${scheme.name}://$authority$basePath');

  String get baseUrl => baseUri.toString();

  bool isAtsHttpHostAllowed(List<String> allowedHosts) {
    if (!isHttp) return true;
    final normalized = host.toLowerCase();
    return allowedHosts.any((entry) => entry.toLowerCase() == normalized);
  }

  /// True when both configs point at the same endpoint. Used to decide whether
  /// changing settings invalidates stored tokens (they belong to one server).
  bool isSameEndpoint(ServerConfig other) =>
      scheme == other.scheme &&
      host == other.host &&
      port == other.port &&
      basePath == other.basePath;

  /// REST endpoint URI. [basePath] is preserved for every call so all modules
  /// share exactly the same configured endpoint.
  Uri uri(String path, [Map<String, String>? query]) {
    final endpoint = path.startsWith('/') ? path : '/$path';
    return baseUri.replace(
      path: '$basePath$endpoint',
      queryParameters: (query == null || query.isEmpty) ? null : query,
    );
  }

  /// HTTP maps to `ws`, HTTPS maps to `wss`. Nothing in the app may force WSS
  /// when the configured API is plain HTTP.
  Uri webSocketUri(String path, [Map<String, String>? query]) {
    final wsScheme = isHttps ? 'wss' : 'ws';
    final endpoint = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$wsScheme://$authority$basePath$endpoint');
    return uri.replace(
      queryParameters: (query == null || query.isEmpty) ? null : query,
    );
  }

  ServerConfig copyWith({
    ApiScheme? scheme,
    String? host,
    int? port,
    bool clearPort = false,
    String? basePath,
    bool? httpRiskAccepted,
  }) {
    return ServerConfig(
      scheme: scheme ?? this.scheme,
      host: host ?? this.host,
      port: clearPort ? null : (port ?? this.port),
      basePath: basePath ?? this.basePath,
      httpRiskAccepted: httpRiskAccepted ?? this.httpRiskAccepted,
    );
  }

  Map<String, dynamic> toJson() => {
        'scheme': scheme.name,
        'host': host,
        'port': port,
        'base_path': basePath,
        'http_risk_accepted': httpRiskAccepted,
      };

  factory ServerConfig.fromJson(Map<String, dynamic> json) {
    final rawScheme = json['scheme']?.toString().toLowerCase();
    if (rawScheme != 'http' && rawScheme != 'https') {
      throw const ApiException(
          code: 'invalid_server_url', detail: 'invalid_saved_scheme');
    }
    final rawPort = json['port'];
    final port = rawPort is int ? rawPort : int.tryParse(rawPort?.toString() ?? '');
    return ServerConfig(
      scheme: rawScheme == 'http' ? ApiScheme.http : ApiScheme.https,
      host: json['host']?.toString() ?? '',
      port: port,
      basePath: json['base_path']?.toString() ?? '',
      httpRiskAccepted: json['http_risk_accepted'] == true,
    );
  }

  static String _normalizeHost(String value) {
    final host = value.trim().toLowerCase();
    if (host.startsWith('[') && host.endsWith(']')) return host;
    return host;
  }

  static String _normalizePath(String value) {
    if (value.isEmpty || value == '/') return '';
    final prefixed = value.startsWith('/') ? value : '/$value';
    var normalized = prefixed;
    while (normalized.length > 1 && normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    return normalized;
  }

  void _validate() {
    if (host.isEmpty || host.length > 253) {
      throw const ApiException(
          code: 'invalid_server_url', detail: 'invalid_host');
    }
    if (host.contains(RegExp(r'\s')) ||
        host.contains('/') ||
        host.contains('?') ||
        host.contains('#') ||
        host.contains('@')) {
      throw const ApiException(
          code: 'invalid_server_url', detail: 'invalid_host_characters');
    }
    final parsedPort = port;
    if (parsedPort != null && (parsedPort < 1 || parsedPort > 65535)) {
      throw const ApiException(
          code: 'invalid_server_url', detail: 'invalid_port');
    }
    if (basePath.isNotEmpty &&
        (!basePath.startsWith('/') ||
            basePath.contains('//') ||
            basePath.contains('?') ||
            basePath.contains('#'))) {
      throw const ApiException(
          code: 'invalid_server_url', detail: 'invalid_base_path');
    }
  }

  @override
  bool operator ==(Object other) =>
      other is ServerConfig &&
      other.scheme == scheme &&
      other.host == host &&
      other.port == port &&
      other.basePath == basePath &&
      other.httpRiskAccepted == httpRiskAccepted;

  @override
  int get hashCode => Object.hash(scheme, host, port, basePath, httpRiskAccepted);

  @override
  String toString() => 'ServerConfig($baseUrl, httpRiskAccepted: $httpRiskAccepted)';
}
