import 'package:flutter/foundation.dart';
import 'package:flutter_vless/flutter_vless.dart';

import '../core/app_config.dart';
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
      : diagnostics = diagnostics ?? VpnDiagnostics() {
    _engine = FlutterVless(onStatusChanged: _handleStatus);
  }

  late final FlutterVless _engine;
  bool _initialized = false;
  bool _disposed = false;

  VpnPhase _phase = VpnPhase.disconnected;
  VlessStatus? _lastStatus;
  String? _lastError;
  VpnFailure? _lastFailure;

  final VpnDiagnostics diagnostics;

  VpnPhase get phase => _phase;
  VlessStatus? get lastStatus => _lastStatus;
  String? get lastError => _lastError;
  VpnFailure? get lastFailure => _lastFailure;

  int get durationSeconds => _lastStatus?.duration ?? 0;
  int get uploadBytes => _lastStatus?.upload ?? 0;
  int get downloadBytes => _lastStatus?.download ?? 0;
  int get uploadBps => _lastStatus?.uploadSpeed ?? 0;
  int get downloadBps => _lastStatus?.downloadSpeed ?? 0;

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
        break;
      case VlessConnectionState.unknown:
        break;
    }
    _notify();
  }

  Future<void> initialize() async {
    if (_initialized) return;
    diagnostics.add('initialize', 'begin');
    try {
      await _engine.initializeVless(
        providerBundleIdentifier: AppConfig.baseBundleIdentifier,
        groupIdentifier: AppConfig.appGroupIdentifier,
      );
      _initialized = true;
      diagnostics.add('initialize', 'ok');
    } catch (error) {
      final failure = vpnFailure(error);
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
    _phase = VpnPhase.connecting;
    diagnostics.add('start', 'begin');
    _notify();

    try {
      await initialize();
      diagnostics.add('permission', 'begin');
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
      final routing = await _routingIntent();
      diagnostics.add('start', 'native-request');
      await _engine.startVless(
        remark: remark,
        config: xrayConfig,
        proxyOnly: false,
        vpnRouting: routing,
      );
      // Native status events own the connected transition.
    } catch (error) {
      final failure = vpnFailure(error);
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
    super.dispose();
  }
}
