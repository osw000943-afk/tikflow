import 'package:flutter/foundation.dart';

/// Compile-time and runtime configuration for TikFlow.
///
/// The compile-time URL is only a **default**. The active API endpoint is held
/// by the runtime ServerConfig and can be changed and persisted at runtime.
/// Both `http` and `https` are accepted; TLS validation is never relaxed for
/// `https`.
class AppConfig {
  AppConfig._();

  static const String appName = 'TikFlow';

  /// Base bundle identifier used by the app and the packet-tunnel extension.
  /// The plugin appends `.XrayTunnel` internally.
  static const String baseBundleIdentifier = 'com.tikflow.app';
  static const String appGroupIdentifier = 'group.com.tikflow.app';

  /// Default control API endpoint. A saved user configuration takes precedence.
  static const String apiBaseUrl = String.fromEnvironment(
    'TIKFLOW_API_BASE_URL',
    defaultValue: 'https://vn-hn.cldcode.host:23952',
  );

  /// Hosts that have a matching domain-scoped ATS exception in
  /// `ios/Runner/Info.plist`. ATS exceptions are baked into the bundle at build
  /// time and cannot be added at runtime, so plain HTTP is only permitted for
  /// these hosts. Keep this list identical to `NSExceptionDomains` in Info.plist.
  static const String atsHttpDomainsRaw = String.fromEnvironment(
    'TIKFLOW_ATS_HTTP_DOMAINS',
    defaultValue: 'vn-hn.cldcode.host',
  );

  static List<String> get atsHttpDomains => atsHttpDomainsRaw
      .split(',')
      .map((entry) => entry.trim().toLowerCase())
      .where((entry) => entry.isNotEmpty)
      .toList(growable: false);

  /// Client version reported to device registration (kept short, <= 24 chars).
  static const String clientVersion = String.fromEnvironment(
    'TIKFLOW_CLIENT_VERSION',
    defaultValue: '1.0.1',
  );

  /// Development-only escape hatch for the self-signed test backend
  /// (CN=localhost). Release builds can never enable it, even if the define is
  /// accidentally supplied to a release pipeline.
  static bool get allowUntrustedTls =>
      !kReleaseMode &&
      const bool.fromEnvironment(
        'TIKFLOW_DEV_ALLOW_UNTRUSTED_TLS',
        defaultValue: false,
      );

  /// Debug builds never arm iOS On Demand, avoiding reconnect loops while a
  /// development backend or self-signed certificate is being debugged.
  static bool get disableOnDemandInDev => !kReleaseMode;

  static const Duration requestTimeout = Duration(seconds: 20);
  static const Duration connectTimeout = Duration(seconds: 15);
}
