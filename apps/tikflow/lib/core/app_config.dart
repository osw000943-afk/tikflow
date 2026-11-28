import 'package:flutter/foundation.dart';

/// Compile-time and runtime configuration for TikFlow.
///
/// The backend currently exposes a plain-HTTP control API. Credentials and
/// tokens must never be sent over HTTP silently, so the client refuses insecure
/// transports in release builds unless the build explicitly opts in with:
///
///   --dart-define=TIKFLOW_ALLOW_INSECURE_HTTP=true
///
/// The UI also surfaces a persistent warning whenever HTTP is in use.
class AppConfig {
  AppConfig._();

  static const String appName = 'TikFlow';

  /// Base bundle identifier used by the app and the packet-tunnel extension.
  /// The plugin appends `.XrayTunnel` internally.
  static const String baseBundleIdentifier = 'com.tikflow.app';
  static const String appGroupIdentifier = 'group.com.tikflow.app';

  /// Published backend endpoint. Host/port must not be changed by the client.
  static const String apiBaseUrl = String.fromEnvironment(
    'TIKFLOW_API_BASE_URL',
    defaultValue: 'http://vn-hn.cldcode.host:23952',
  );

  /// Client version reported to device registration (kept short, <= 24 chars).
  static const String clientVersion = String.fromEnvironment(
    'TIKFLOW_CLIENT_VERSION',
    defaultValue: '1.0.0',
  );

  static const bool _insecureOverride = bool.fromEnvironment(
    'TIKFLOW_ALLOW_INSECURE_HTTP',
  );

  /// Whether a non-HTTPS API base is permitted at all.
  ///
  /// Debug builds allow it for local development; release builds require an
  /// explicit opt-in so an insecure production build cannot happen silently.
  static bool get allowInsecureHttp => _insecureOverride || !kReleaseMode;

  static Uri get apiBase => Uri.parse(apiBaseUrl);

  static bool get isHttps => apiBase.scheme == 'https';

  /// True when the app is talking to the API without TLS.
  static bool get isTransportInsecure => !isHttps;

  static const Duration requestTimeout = Duration(seconds: 20);
  static const Duration connectTimeout = Duration(seconds: 15);
}
