/// Compile-time and runtime configuration for TikFlow.
///
/// The control API is HTTPS-only. HTTP is never used as a default and there is
/// no runtime or release fallback to plain HTTP. A non-HTTPS override is
/// rejected before any request leaves the device.
class AppConfig {
  AppConfig._();

  static const String appName = 'TikFlow';

  /// Base bundle identifier used by the app and the packet-tunnel extension.
  /// The plugin appends `.XrayTunnel` internally.
  static const String baseBundleIdentifier = 'com.tikflow.app';
  static const String appGroupIdentifier = 'group.com.tikflow.app';

  /// Published HTTPS backend endpoint. Host/port must not be changed by the
  /// client; an override is only accepted when it keeps TLS enabled.
  static const String apiBaseUrl = String.fromEnvironment(
    'TIKFLOW_API_BASE_URL',
    defaultValue: 'https://vn-hn.cldcode.host:23952',
  );

  /// Client version reported to device registration (kept short, <= 24 chars).
  static const String clientVersion = String.fromEnvironment(
    'TIKFLOW_CLIENT_VERSION',
    defaultValue: '1.0.0',
  );

  static Uri get apiBase {
    final uri = Uri.parse(apiBaseUrl);
    if (uri.scheme != 'https') {
      throw const FormatException(
        'TIKFLOW_API_BASE_URL must use https; HTTP is not permitted.',
      );
    }
    return uri;
  }

  static bool get isHttps => Uri.parse(apiBaseUrl).scheme == 'https';

  static bool get isTransportSecure => isHttps;

  static const Duration requestTimeout = Duration(seconds: 20);
  static const Duration connectTimeout = Duration(seconds: 15);
}
