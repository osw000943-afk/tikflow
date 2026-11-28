import 'json_utils.dart';

class SpeedSample {
  const SpeedSample({required this.upBps, required this.downBps});

  final int upBps;
  final int downBps;

  int get totalBps => upBps + downBps;
}

class VpnSessionInfo {
  const VpnSessionInfo({
    required this.id,
    required this.startedAt,
    required this.uploadBytes,
    required this.downloadBytes,
    required this.status,
  });

  final int id;
  final String? startedAt;
  final int? uploadBytes;
  final int? downloadBytes;
  final String? status;

  factory VpnSessionInfo.fromJson(Map<String, dynamic> json) {
    return VpnSessionInfo(
      id: readInt(json, 'id') ?? 0,
      startedAt: readString(json, 'started_at'),
      uploadBytes: readInt(json, 'upload_bytes'),
      downloadBytes: readInt(json, 'download_bytes'),
      status: readString(json, 'status'),
    );
  }
}

class ServerInfo {
  const ServerInfo({
    required this.apiLatencyMs,
    required this.reachable,
    required this.mode,
  });

  final double? apiLatencyMs;
  final bool reachable;
  final String? mode;

  factory ServerInfo.fromJson(Map<String, dynamic> json) {
    return ServerInfo(
      apiLatencyMs: readDouble(json, 'api_latency_ms'),
      reachable: readBool(json, 'reachable'),
      mode: readString(json, 'mode'),
    );
  }
}

class VpnMetricsResponse {
  const VpnMetricsResponse({
    required this.active,
    required this.tunnelOpen,
    required this.usedUpload,
    required this.usedDownload,
    required this.usedBytes,
    required this.overheadBytes,
    required this.quotaBytes,
    required this.remainingBytes,
    required this.upBps,
    required this.downBps,
    required this.totalBps,
    required this.rateWindowMs,
    required this.rateSource,
    required this.liveUpBps,
    required this.liveDownBps,
    required this.sessions,
    required this.server,
    required this.generatedAt,
    required this.lastTrafficAt,
  });

  final bool active;
  final bool tunnelOpen;
  final int? usedUpload;
  final int? usedDownload;
  final int? usedBytes;
  final int? overheadBytes;
  final int? quotaBytes;
  final int? remainingBytes;
  final int? upBps;
  final int? downBps;
  final int? totalBps;
  final int? rateWindowMs;
  final String? rateSource;
  final int? liveUpBps;
  final int? liveDownBps;
  final List<VpnSessionInfo> sessions;
  final ServerInfo? server;
  final String? generatedAt;
  final String? lastTrafficAt;

  factory VpnMetricsResponse.fromJson(Map<String, dynamic> json) {
    final serverJson = readMap(json, 'server');
    return VpnMetricsResponse(
      active: readBool(json, 'active'),
      tunnelOpen: readBool(json, 'tunnel_open'),
      usedUpload: readInt(json, 'used_upload'),
      usedDownload: readInt(json, 'used_download'),
      usedBytes: readInt(json, 'used_bytes'),
      overheadBytes: readInt(json, 'overhead_bytes'),
      quotaBytes: readInt(json, 'quota_bytes'),
      remainingBytes: readInt(json, 'remaining_bytes'),
      upBps: readInt(json, 'up_bps'),
      downBps: readInt(json, 'down_bps'),
      totalBps: readInt(json, 'total_bps'),
      rateWindowMs: readInt(json, 'rate_window_ms'),
      rateSource: readString(json, 'rate_source'),
      liveUpBps: readInt(json, 'live_up_bps'),
      liveDownBps: readInt(json, 'live_down_bps'),
      sessions: readList(json, 'sessions')
          .whereType<Map>()
          .map((e) => VpnSessionInfo.fromJson(e.cast<String, dynamic>()))
          .toList(growable: false),
      server: serverJson == null ? null : ServerInfo.fromJson(serverJson),
      generatedAt: readString(json, 'generated_at'),
      lastTrafficAt: readString(json, 'last_traffic_at'),
    );
  }
}

/// `GET /api/friend/live`
class LiveStats {
  const LiveStats({
    required this.active,
    required this.usedBytes,
    required this.remainingBytes,
    required this.quotaBytes,
    required this.upBps,
    required this.downBps,
    required this.totalBps,
    required this.usedUpload,
    required this.usedDownload,
  });

  final bool active;
  final int? usedBytes;
  final int? remainingBytes;
  final int? quotaBytes;
  final int? upBps;
  final int? downBps;
  final int? totalBps;
  final int? usedUpload;
  final int? usedDownload;

  factory LiveStats.fromJson(Map<String, dynamic> json) {
    return LiveStats(
      active: readBool(json, 'active'),
      usedBytes: readInt(json, 'used_bytes'),
      remainingBytes: readInt(json, 'remaining_bytes'),
      quotaBytes: readInt(json, 'quota_bytes'),
      upBps: readInt(json, 'up_bps'),
      downBps: readInt(json, 'down_bps'),
      totalBps: readInt(json, 'total_bps'),
      usedUpload: readInt(json, 'used_upload'),
      usedDownload: readInt(json, 'used_download'),
    );
  }
}

/// `GET /api/friend/me` (UUID and subscription fields are intentionally ignored).
class FriendAccount {
  const FriendAccount({
    required this.username,
    required this.displayName,
    required this.enabled,
    required this.exhausted,
    required this.quotaBytes,
    required this.usedUpload,
    required this.usedDownload,
    required this.remainingBytes,
    required this.expiresAt,
    required this.createdAt,
    required this.lastConnection,
  });

  final String username;
  final String displayName;
  final bool enabled;
  final bool exhausted;
  final int? quotaBytes;
  final int? usedUpload;
  final int? usedDownload;
  final int? remainingBytes;
  final String? expiresAt;
  final String? createdAt;
  final String? lastConnection;

  int? get usedBytes {
    if (usedUpload == null && usedDownload == null) return null;
    return (usedUpload ?? 0) + (usedDownload ?? 0);
  }

  factory FriendAccount.fromJson(Map<String, dynamic> json) {
    final userJson = readMap(json, 'user') ?? json;
    return FriendAccount(
      username: readString(userJson, 'username') ?? '',
      displayName: readString(userJson, 'display_name') ?? '',
      enabled: readBool(userJson, 'enabled'),
      exhausted: readBool(userJson, 'exhausted'),
      quotaBytes: readInt(userJson, 'quota_bytes'),
      usedUpload: readInt(userJson, 'used_upload'),
      usedDownload: readInt(userJson, 'used_download'),
      remainingBytes: readInt(userJson, 'remaining_bytes'),
      expiresAt: readString(userJson, 'expires_at'),
      createdAt: readString(userJson, 'created_at'),
      lastConnection: readString(userJson, 'last_connection'),
    );
  }
}
