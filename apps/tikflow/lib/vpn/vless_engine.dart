import 'package:flutter/foundation.dart';
import 'package:flutter_vless/flutter_vless.dart';

import '../core/app_config.dart';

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
class VlessEngine extends ChangeNotifier {
  VlessEngine() {
    _engine = FlutterVless(onStatusChanged: _handleStatus);
  }

  late final FlutterVless _engine;
  bool _initialized = false;
  bool _disposed = false;

  VpnPhase _phase = VpnPhase.disconnected;
  VlessStatus? _lastStatus;
  String? _lastError;

  VpnPhase get phase => _phase;
  VlessStatus? get lastStatus => _lastStatus;
  String? get lastError => _lastError;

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
        break;
      case VlessConnectionState.connecting:
        _phase = (_phase == VpnPhase.connected ||
                _phase == VpnPhase.reconnecting)
            ? VpnPhase.reconnecting
            : VpnPhase.connecting;
        break;
      case VlessConnectionState.disconnecting:
        _phase = VpnPhase.disconnecting;
        break;
      case VlessConnectionState.disconnected:
        _phase = VpnPhase.disconnected;
        break;
      case VlessConnectionState.unknown:
        break;
    }
    _notify();
  }

  Future<void> initialize() async {
    if (_initialized) return;
    await _engine.initializeVless(
      providerBundleIdentifier: AppConfig.baseBundleIdentifier,
      groupIdentifier: AppConfig.appGroupIdentifier,
    );
    _initialized = true;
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
    _phase = VpnPhase.connecting;
    _notify();

    try {
      await initialize();
      final permitted = await _engine.requestPermission();
      if (!permitted) {
        throw const _EngineFailure('VPN permission was not granted.');
      }
      await _engine.startVless(
        remark: remark,
        config: xrayConfig,
        proxyOnly: false,
        vpnRouting: const VpnRoutingOptions(defaultOutboundTag: 'proxy'),
      );
      // Native status events own the connected transition.
    } catch (error) {
      _phase = VpnPhase.error;
      _lastError = _friendlyError(error);
      _notify();
      rethrow;
    }
  }

  Future<void> disconnect() async {
    if (_phase == VpnPhase.disconnected) return;
    _phase = VpnPhase.disconnecting;
    _notify();
    try {
      await _engine.stopVless();
      _phase = VpnPhase.disconnected;
      _lastError = null;
    } catch (error) {
      _phase = VpnPhase.error;
      _lastError = _friendlyError(error);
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
      return value > 0 ? value : null;
    } catch (_) {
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

  String _friendlyError(Object error) {
    if (error is _EngineFailure) return error.message;
    if (error is ArgumentError) {
      return 'Cấu hình VPN do máy chủ cấp không hợp lệ.';
    }
    return 'Không thể khởi động VPN. Kiểm tra quyền VPN và kết nối mạng.';
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class _EngineFailure implements Exception {
  const _EngineFailure(this.message);
  final String message;
}
