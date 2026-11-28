import 'json_utils.dart';

/// Backend-issued VPN endpoint. Never log or display [uuid].
class VpnEndpointConfig {
  const VpnEndpointConfig({
    required this.uuid,
    required this.address,
    required this.port,
    required this.network,
    required this.security,
    required this.sni,
    required this.host,
    required this.path,
    required this.flow,
    required this.name,
    required this.mtu,
  });

  final String uuid;
  final String address;
  final int port;
  final String network;
  final String security;
  final String sni;
  final String host;
  final String path;
  final String flow;
  final String name;
  final int mtu;

  factory VpnEndpointConfig.fromJson(Map<String, dynamic> json) {
    return VpnEndpointConfig(
      uuid: readString(json, 'uuid') ?? '',
      address: readString(json, 'address') ?? '',
      port: readInt(json, 'port') ?? 443,
      network: readString(json, 'network') ?? 'tcp',
      security: readString(json, 'security') ?? 'none',
      sni: readString(json, 'sni') ?? '',
      host: readString(json, 'host') ?? '',
      path: readString(json, 'path') ?? '',
      flow: readString(json, 'flow') ?? '',
      name: readString(json, 'name') ?? '',
      mtu: readInt(json, 'mtu') ?? 1400,
    );
  }

  @override
  String toString() => 'VpnEndpointConfig(<redacted>)';
}

class VpnConfigResponse {
  const VpnConfigResponse({
    required this.ok,
    required this.ready,
    required this.serverReady,
    required this.accountReady,
    required this.configReady,
    required this.uri,
    required this.config,
    required this.mode,
  });

  final bool ok;
  final bool ready;
  final bool serverReady;
  final bool accountReady;
  final bool configReady;
  final String? uri;
  final VpnEndpointConfig? config;
  final String mode;

  factory VpnConfigResponse.fromJson(Map<String, dynamic> json) {
    final configJson = readMap(json, 'config');
    final rawUri = readString(json, 'uri');
    return VpnConfigResponse(
      ok: readBool(json, 'ok'),
      ready: readBool(json, 'ready'),
      serverReady: readBool(json, 'server_ready'),
      accountReady: readBool(json, 'account_ready'),
      configReady: readBool(json, 'config_ready'),
      uri: (rawUri == null || rawUri.isEmpty) ? null : rawUri,
      config: configJson == null ? null : VpnEndpointConfig.fromJson(configJson),
      mode: readString(json, 'mode') ?? 'tcp',
    );
  }

  bool get hasUsableUri => ready && configReady && uri != null;
}

class VpnStatusResponse {
  const VpnStatusResponse({
    required this.serverReady,
    required this.accountReady,
    required this.configReady,
    required this.tunnelActive,
    required this.usedBytes,
    required this.remainingBytes,
    required this.publicEndpoint,
    required this.lastTrafficAt,
    required this.transportObserved,
    required this.serverTime,
  });

  final bool serverReady;
  final bool accountReady;
  final bool configReady;
  final bool tunnelActive;
  final int? usedBytes;
  final int? remainingBytes;
  final String? publicEndpoint;
  final String? lastTrafficAt;
  final String? transportObserved;
  final String? serverTime;

  factory VpnStatusResponse.fromJson(Map<String, dynamic> json) {
    return VpnStatusResponse(
      serverReady: readBool(json, 'server_ready'),
      accountReady: readBool(json, 'account_ready'),
      configReady: readBool(json, 'config_ready'),
      tunnelActive: readBool(json, 'tunnel_active'),
      usedBytes: readInt(json, 'used_bytes'),
      remainingBytes: readInt(json, 'remaining_bytes'),
      publicEndpoint: readString(json, 'public_endpoint'),
      lastTrafficAt: readString(json, 'last_traffic_at'),
      transportObserved: readString(json, 'transport_observed'),
      serverTime: readString(json, 'server_time'),
    );
  }
}
