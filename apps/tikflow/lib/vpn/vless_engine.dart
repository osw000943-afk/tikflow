import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_vless/flutter_vless.dart';

import '../core/app_config.dart';
import '../core/tikflow_log.dart';
import 'vpn_diagnostics.dart';
import 'vpn_failure.dart';

enum VpnPhase {
  disconnected,
  connecting,
  connected,
  reconnecting,
  disconnecting,
  error,
}

/// Thin wrapper around the flutter_vless engine (Xray + Network Extension).
///
/// It never reports `connected` merely because a start request was accepted:
/// the phase follows native status events from the packet-tunnel provider.
/// Failures carry the native stage/code so the UI can show the real cause.
class VlessEngine extends ChangeNotifier {
  VlessEngine({VpnDiagnostics? diagnostics})
      : diagnostics = diagnostics ?? VpnDiagnostics(),
        _options = AppConfig.disableOnDemandInDev
            ? const VlessOptions(
                protection: ProtectionOptions(onDemand: OnDemandMode.disabled),
              )
            : const VlessOptions() {
    _engine = FlutterVless(onStatusChanged: _handleStatus, options: _options);
  }

  final VlessOptions _options;
  late final FlutterVless _engine;
  bool _initialized = false;
  bool _disposed = false;

  VpnPhase _phase = VpnPhase.disconnected;
  VlessStatus? _lastStatus;
  String? _lastError;
  VpnFailure? _lastFailure;

  int? _sharedBytesIn;
  int? _sharedBytesOut;
  DateTime? _sharedAt;
  int _sharedUploadBps = 0;
  int _sharedDownloadBps = 0;
  Timer? _statsTimer;

  final VpnDiagnostics diagnostics;

  VpnPhase get phase => _phase;
  VlessStatus? get lastStatus => _lastStatus;
  String? get lastError => _lastError;
  VpnFailure? get lastFailure => _lastFailure;

  int get durationSeconds => _lastStatus?.duration ?? 0;
  int get uploadBytes => _sharedBytesOut ?? _lastStatus?.upload ?? 0;
  int get downloadBytes => _sharedBytesIn ?? _lastStatus?.download ?? 0;

  // Shared App Group counters are authoritative once the extension publishes
  // them. Before that, fall back to the status stream. A tunnel that is not
  // connected never reports traffic.
  int get uploadBps => _phase == VpnPhase.connected
      ? (_sharedAt != null ? _sharedUploadBps : _lastStatus?.uploadSpeed ?? 0)
      : 0;
  int get downloadBps => _phase == VpnPhase.connected
      ? (_sharedAt != null ? _sharedDownloadBps : _lastStatus?.downloadSpeed ?? 0)
      : 0;

  bool get isActive =>
      _phase == VpnPhase.connected ||
      _phase == VpnPhase.connecting ||
      _phase == VpnPhase.reconnecting;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _handleStatus(VlessStatus status) {
    _lastStatus = status;
    switch (status.connectionState) {
      case VlessConnectionState.connected:
        _phase = VpnPhase.connected;
        _lastError = null;
        _lastFailure = null;
        diagnostics.add('establishment', 'provider-connected');
        _startStatsPolling();
        break;
      case VlessConnectionState.connecting:
        _phase = (_phase == VpnPhase.connected ||
                _phase == VpnPhase.reconnecting)
            ? VpnPhase.reconnecting
            : VpnPhase.connecting;
        diagnostics.add('handshake', 'provider-connecting');
        break;
      case VlessConnectionState.disconnecting:
        _phase = VpnPhase.disconnecting;
        diagnostics.add('termination', 'provider-disconnecting');
        break;
      case VlessConnectionState.disconnected:
        _phase = VpnPhase.disconnected;
        diagnostics.add('termination', 'provider-disconnected');
        _stopStatsPolling();
        break;
      case VlessConnectionState.unknown:
        break;
    }
    _notify();
  }

  Future<void> initialize() async {
    if (_initialized) return;
    diagnostics.add('initialize', 'begin');
    TikFlowLog.vpnEngine(
      'initialize begin onDemand=${AppConfig.disableOnDemandInDev ? 'disabled-dev' : 'default'}',
    );
    try {
      await _engine.initializeVless(
        providerBundleIdentifier: AppConfig.baseBundleIdentifier,
        groupIdentifier: AppConfig.appGroupIdentifier,
      );
      _initialized = true;
      diagnostics.add('initialize', 'ok');
      TikFlowLog.vpnEngine('initialize ok');
    } catch (error) {
      final failure = vpnFailure(error);
      TikFlowLog.vpnEngine('initialize failed ${failure.detailLabel}');
      _recordFailure(failure);
      throw failure;
    }
  }

  /// Only request the native routing bridge when the loaded Core advertises it.
  /// A patched runtime keeps the previous behaviour; a runtime without that
  /// capability takes the ordinary adapter path instead of failing to start.
  Future<VpnRoutingOptions?> _routingIntent() async {
    try {
      final capabilities = await _engine.getCoreCapabilities();
      if (capabilities.vpnRouting) {
        diagnostics.add('prepare', 'routing-native');
        return const VpnRoutingOptions(defaultOutboundTag: 'proxy');
      }
      diagnostics.add('prepare', 'routing-ordinary');
      return null;
    } catch (_) {
      diagnostics.add('prepare', 'routing-capability-unavailable',
          level: VpnDiagnosticLevel.warning);
      return null;
    }
  }

  Future<void> connect({
    required String xrayConfig,
    required String remark,
  }) async {
    if (_phase == VpnPhase.connecting ||
        _phase == VpnPhase.connected ||
        _phase == VpnPhase.reconnecting) {
      return;
    }
    _lastError = null;
    _lastFailure = null;
    _sharedBytesIn = null;
    _sharedBytesOut = null;
    _sharedAt = null;
    _sharedUploadBps = 0;
    _sharedDownloadBps = 0;
    _phase = VpnPhase.connecting;
    diagnostics.add('start', 'begin');
    TikFlowLog.vpnEngine('connect begin');
    _notify();

    try {
      await initialize();
      diagnostics.add('permission', 'begin');
      TikFlowLog.vpnEngine('requestPermission begin');
      final permitted = await _engine.requestPermission();
      if (!permitted) {
        throw const VpnFailure(
          code: 'VPN_PERMISSION_ERROR',
          stage: VpnStage.permission,
          message: 'Không thiết lập được cấu hình Network Extension. '
              'Kiểm tra entitlements và provisioning profile.',
        );
      }
      diagnostics.add('permission', 'ok');
      TikFlowLog.vpnEngine('permission ok');
      final routing = await _routingIntent();
      diagnostics.add('start', 'native-request');
      TikFlowLog.vpnEngine('startVless requested');
      await _engine.startVless(
        remark: remark,
        config: xrayConfig,
        proxyOnly: false,
        vpnRouting: routing,
      );
      // Native status events own the connected transition.
    } catch (error) {
      final failure = vpnFailure(error);
      TikFlowLog.vpnEngine('connect failed ${failure.detailLabel}');
      _recordFailure(failure);
      throw failure;
    }
  }

  Future<void> disconnect() async {
    if (_phase == VpnPhase.disconnected) return;
    _phase = VpnPhase.disconnecting;
    diagnostics.add('stop', 'begin');
    _notify();
    try {
      await _engine.stopVless();
      _phase = VpnPhase.disconnected;
      _lastError = null;
      _stopStatsPolling();
      diagnostics.add('stop', 'ok');
    } catch (error) {
      final failure = vpnFailure(error);
      _recordFailure(failure);
    }
    _notify();
  }

  /// Measures latency through the active tunnel, not the control API.
  Future<int?> measureTunnelLatency() async {
    if (_phase != VpnPhase.connected) return null;
    try {
      final value = await _engine.getConnectedServerDelay(
        url: 'https://www.gstatic.com/generate_204',
      );
      diagnostics.add('handshake', value > 0 ? 'tunnel-delay-ok' : 'tunnel-delay-failed',
          detail: value > 0 ? '$value ms' : null);
      return value > 0 ? value : null;
    } catch (_) {
      diagnostics.add('handshake', 'tunnel-delay-error',
          level: VpnDiagnosticLevel.warning);
      return null;
    }
  }

  Future<String?> coreVersion() async {
    try {
      await initialize();
      return await _engine.getCoreVersion();
    } catch (_) {
      return null;
    }
  }

  void _startStatsPolling() {
    if (_statsTimer != null) return;
    TikFlowLog.vpnEngine('start App Group stats polling');
    unawaited(_pollSharedStats());
    _statsTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => unawaited(_pollSharedStats()),
    );
  }

  void _stopStatsPolling() {
    if (_statsTimer == null) return;
    TikFlowLog.vpnEngine('stop App Group stats polling');
    _statsTimer?.cancel();
    _statsTimer = null;
    _sharedAt = null;
    _sharedUploadBps = 0;
    _sharedDownloadBps = 0;
  }

  Future<void> _pollSharedStats() async {
    if (_phase != VpnPhase.connected) return;
    try {
      final stats = await _engine.getSharedTrafficStats(
        groupIdentifier: AppConfig.appGroupIdentifier,
      );
      if (stats == null || _phase != VpnPhase.connected) return;
      final now = DateTime.now();
      final previousAt = _sharedAt;
      final elapsedMs = previousAt == null ? 0 : now.difference(previousAt).inMilliseconds;
      if (elapsedMs > 0) {
        final downDelta = stats.bytesIn - (_sharedBytesIn ?? stats.bytesIn);
        final upDelta = stats.bytesOut - (_sharedBytesOut ?? stats.bytesOut);
        _sharedDownloadBps = downDelta >= 0 ? downDelta * 1000 ~/ elapsedMs : 0;
        _sharedUploadBps = upDelta >= 0 ? upDelta * 1000 ~/ elapsedMs : 0;
      }
      _sharedBytesIn = stats.bytesIn;
      _sharedBytesOut = stats.bytesOut;
      _sharedAt = now;
      diagnostics.add('traffic', 'app-group-sample');
      _notify();
    } catch (_) {
      // Keep the last verified sample; never invent counters.
      diagnostics.add('traffic', 'app-group-sample-unavailable',
          level: VpnDiagnosticLevel.warning);
    }
  }

  void _recordFailure(VpnFailure failure) {
    _phase = VpnPhase.error;
    _lastFailure = failure;
    _lastError = failure.message;
    diagnostics.error(
      failure.stage.name,
      'failed',
      code: failure.code,
      detail: failure.nativeCode == null
          ? null
          : '${failure.domain ?? 'native'}/${failure.nativeCode}',
    );
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _statsTimer?.cancel();
    _statsTimer = null;
    super.dispose();
  }
}
