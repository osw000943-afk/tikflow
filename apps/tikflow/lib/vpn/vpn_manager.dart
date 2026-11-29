import 'package:flutter/foundation.dart';

import '../auth/token_store.dart';
import '../core/tikflow_log.dart';
import '../networking/api_client.dart';
import '../networking/api_exception.dart';
import '../services/device_registration_service.dart';
import '../services/tunnel_metrics_service.dart';
import '../services/vpn_configuration_service.dart';
import 'vless_engine.dart';
import 'vpn_diagnostics.dart';
import 'vpn_failure.dart';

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
    VpnDiagnostics? diagnostics,
  }) : diagnostics = diagnostics ?? VpnDiagnostics() {
    // Initialize before any listener/UI can read `engine`. Keeping the field
    // nullable removes the possibility of a LateInitializationError entirely.
    final resolved = engine ?? VlessEngine(diagnostics: this.diagnostics);
    this.engine = resolved;
    resolved.addListener(_onEngineChanged);
  }

  final ApiClient api;
  final TokenStore tokenStore;
  final VpnConfigurationService configService;
  final DeviceRegistrationService deviceService;
  final TunnelMetricsService metrics;
  VlessEngine? engine;
  final VpnDiagnostics diagnostics;

  bool _busy = false;
  String? _error;
  String? _errorDetail;
  VpnFailure? _lastFailure;
  DateTime? _connectedAt;
  bool _disposed = false;

  bool get busy => _busy;
  String? get error => _error;
  String? get errorDetail => _errorDetail;
  VpnFailure? get lastFailure => _lastFailure;
  bool get needsVpnPermission => _lastFailure?.requiresVpnPermission ?? false;
  DateTime? get connectedAt => _connectedAt;
  VpnPhase get phase => engine?.phase ?? VpnPhase.disconnected;

  void clearError() {
    if (_error == null && _errorDetail == null) return;
    _error = null;
    _errorDetail = null;
    _lastFailure = null;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _onEngineChanged() {
    final current = engine;
    if (current == null) return;
    if (current.phase == VpnPhase.connected) {
      _connectedAt ??= DateTime.now();
      metrics.start();
    } else if (current.phase == VpnPhase.disconnected) {
      _connectedAt = null;
      metrics.stop();
    } else if (current.phase == VpnPhase.error) {
      _error = current.lastError;
      _lastFailure = current.lastFailure;
      _errorDetail = _lastFailure?.detailLabel;
      metrics.stop();
    }
    _notify();
  }

  Future<bool> connect() async {
    if (_busy) return false;
    final current = engine;
    if (current == null) {
      _error = 'VPN engine chưa được khởi tạo. Vui lòng thử lại.';
      _errorDetail = 'init · engine-unavailable';
      diagnostics.error('init', 'engine-unavailable');
      TikFlowLog.vpnManager('connect aborted: engine is null');
      _notify();
      return false;
    }
    if (current.phase == VpnPhase.connected ||
        current.phase == VpnPhase.connecting ||
        current.phase == VpnPhase.reconnecting) {
      return false;
    }

    _busy = true;
    _error = null;
    _errorDetail = null;
    _lastFailure = null;
    diagnostics.add('config', 'begin');
    TikFlowLog.vpnManager('connect begin');
    _notify();

    try {
      final deviceId = await deviceService.ensureRegistered();
      final prepared = await configService.prepare(deviceId: deviceId);
      diagnostics.add('config', 'ready');
      TikFlowLog.vpnManager('config ready; starting engine');
      await current.connect(
        xrayConfig: prepared.xrayConfig,
        remark: prepared.remark,
      );
      return true;
    } on ApiException catch (error) {
      _error = error.userMessage;
      _errorDetail = 'config · ${error.code}';
      diagnostics.error('config', 'failed', code: error.code);
      TikFlowLog.vpnManager('config failed ${error.code}');
      return false;
    } catch (error) {
      final failure = vpnFailure(error);
      _error = failure.message;
      _errorDetail = failure.detailLabel;
      _lastFailure = failure;
      TikFlowLog.vpnManager(
        'connect failed ${failure.detailLabel} permission=${failure.requiresVpnPermission}',
      );
      return false;
    } finally {
      _busy = false;
      _notify();
    }
  }

  Future<void> disconnect() async {
    if (_busy) return;
    _busy = true;
    TikFlowLog.vpnManager('disconnect begin');
    _notify();
    try {
      await engine?.disconnect();
    } catch (error) {
      final failure = vpnFailure(error);
      _error = failure.message;
      _errorDetail = failure.detailLabel;
      diagnostics.error('stop', 'failed', code: failure.code);
    } finally {
      metrics.stop();
      _connectedAt = null;
      _busy = false;
      _notify();
    }
  }

  Future<bool> reconnect() async {
    if (_busy) return false;
    diagnostics.add('termination', 'reconnect-requested');
    TikFlowLog.vpnManager('reconnect requested');
    await disconnect();
    return connect();
  }

  /// Stops the tunnel and clears per-session state on logout.
  Future<void> teardown() async {
    metrics.stop();
    metrics.reset();
    try {
      await engine?.disconnect();
    } catch (_) {
      // Best effort on logout.
    }
    deviceService.reset();
    _connectedAt = null;
    _error = null;
    _errorDetail = null;
    _lastFailure = null;
    diagnostics.add('termination', 'teardown');
    TikFlowLog.vpnManager('teardown');
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    final current = engine;
    current?.removeListener(_onEngineChanged);
    engine = null;
    super.dispose();
  }
}
