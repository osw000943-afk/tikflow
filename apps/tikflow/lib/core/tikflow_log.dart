import 'package:flutter/foundation.dart';

/// Single structured log prefix used across TikFlow.
///
/// Messages passed here must already be redacted: no password, token, UUID,
/// raw Xray config or full URL may be rendered.
class TikFlowLog {
  const TikFlowLog._();

  static void startup(String message) =>
      debugPrint('[TikFlow][Startup] $message');

  static void api(String message) => debugPrint('[TikFlow][API] $message');

  static void config(String message) =>
      debugPrint('[TikFlow][Config] $message');

  static void vpnManager(String message) =>
      debugPrint('[TikFlow][VPN Manager] $message');

  static void vpnEngine(String message) =>
      debugPrint('[TikFlow][VPN Engine] $message');

  static void vpnDiagnostics(String message) =>
      debugPrint('[TikFlow][VPN Diagnostics] $message');
}
