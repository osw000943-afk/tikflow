import 'package:flutter/foundation.dart';

import '../auth/token_store.dart';
import '../networking/api_client.dart';
import '../networking/api_exception.dart';
import '../services/device_registration_service.dart';
import '../services/tunnel_metrics_service.dart';
import '../services/vpn_configuration_service.dart';
import 'vless_engine.dart';

/// Orchestrates device registration, backend config fetch and the native tunnel.
///
/// A connect request is only considered successful when the packet-tunnel
/// provider reports CONNECTED through [VlessEngine]. UI must combine this with
/// server status; it must not treat the button press as proof of connectivity.
class VpnManager extends ChangeNotifier {
  VpnManager({
    required this.api,
    required this.tokenStore,
    required this.configService,
    required this.deviceService,
    required this.metrics,
    VlessEngine? engine,
  }) : engine = engine ?? VlessEngine() {
    this.engine.addListener(_onEngineChanged);
  }

  final ApiClient api;
  final TokenStore tokenStore;
  final VpnConfigurationService configService;
  final DeviceRegistrationService deviceService;
  final TunnelMetricsService metrics;
  final VlessEngine engine;

  bool _busy = false;
  String? _error;
  DateTime? _connectedAt;
  bool _disposed = false;

  bool get busy => _busy;
  String? get error => _error;
  DateTime? get connectedAt => _connectedAt;
  VpnPhase get phase => engine.phase;

  void clearError() {
    if (_error == null) return;
    _error = null;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _onEngineChanged() {
    if (engine.phase == VpnPhase.connected) {
      _connectedAt ??= DateTime.now();
      metrics.start();
    } else if (engine.phase == VpnPhase.disconnected) {
      _connectedAt = null;
      metrics.stop();
    } else if (engine.phase == VpnPhase.error) {
      _error = engine.lastError;
      metrics.stop();
    }
    _notify();
  }

  Future<bool> connect() async {
    if (_busy) return false;
    if (engine.phase == VpnPhase.connected ||
        engine.phase == VpnPhase.connecting ||
        engine.phase == VpnPhase.reconnecting) {
      return false;
    }

    _busy = true;
    _error = null;
    _notify();

    try {
      final deviceId = await deviceService.ensureRegistered();
      final prepared = await configService.prepare(deviceId: deviceId);
      await engine.connect(
        xrayConfig: prepared.xrayConfig,
        remark: prepared.remark,
      );
      return true;
    } on ApiException catch (error) {
      _error = error.userMessage;
      return false;
    } catch (_) {
      _error = 'Không thể kết nối VPN. Vui lòng thử lại.';
      return false;
    } finally {
      _busy = false;
      _notify();
    }
  }

  Future<void> disconnect() async {
    if (_busy) return;
    _busy = true;
    _notify();
    try {
      await engine.disconnect();
    } finally {
      metrics.stop();
      _connectedAt = null;
      _busy = false;
      _notify();
    }
  }

  Future<bool> reconnect() async {
    if (_busy) return false;
    await disconnect();
    return connect();
  }

  /// Stops the tunnel and clears per-session state on logout.
  Future<void> teardown() async {
    metrics.stop();
    metrics.reset();
    try {
      await engine.disconnect();
    } catch (_) {
      // Best effort on logout.
    }
    deviceService.reset();
    _connectedAt = null;
    _error = null;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    engine.removeListener(_onEngineChanged);
    super.dispose();
  }
}
