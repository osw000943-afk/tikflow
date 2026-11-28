import 'package:flutter_vless/flutter_vless.dart';

import '../models/vpn_models.dart';
import '../networking/api_client.dart';
import '../networking/api_exception.dart';

class PreparedVpnConfig {
  const PreparedVpnConfig({
    required this.xrayConfig,
    required this.remark,
    required this.endpoint,
  });

  final String xrayConfig;
  final String remark;
  final VpnEndpointConfig? endpoint;
}

/// Fetches the backend-issued VLESS configuration and converts it to the Xray
/// JSON consumed by the iOS packet-tunnel engine.
///
/// The client never generates a UUID, never edits the server address and never
/// falls back to a different profile. `uri` is the source of truth.
class VpnConfigurationService {
  VpnConfigurationService({required this.api});

  final ApiClient api;

  Future<VpnConfigResponse> fetch({required String deviceId}) {
    return api.vpnConfig(deviceId: deviceId);
  }

  Future<PreparedVpnConfig> prepare({required String deviceId}) async {
    final response = await fetch(deviceId: deviceId);
    if (!response.serverReady) {
      throw const ApiException(code: 'not_ready');
    }
    if (!response.accountReady) {
      throw const ApiException(code: 'account_unavailable');
    }
    if (!response.configReady || response.uri == null) {
      throw const ApiException(code: 'not_ready');
    }

    final uri = response.uri!;
    if (!uri.startsWith('vless://')) {
      throw const ApiException(code: 'invalid_config');
    }

    final String xrayJson;
    try {
      final parsed = FlutterVless.parse(uri);
      xrayJson = parsed.getFullConfiguration();
    } catch (_) {
      throw const ApiException(code: 'invalid_config');
    }

    final remark = (response.config?.name.isNotEmpty ?? false)
        ? response.config!.name
        : 'TikFlow';

    return PreparedVpnConfig(
      xrayConfig: xrayJson,
      remark: remark,
      endpoint: response.config,
    );
  }
}
