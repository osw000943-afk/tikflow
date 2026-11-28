import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/metrics_models.dart';
import '../models/vpn_models.dart';
import '../networking/api_client.dart';
import '../vpn/vless_engine.dart';

/// Polls real server-observed metrics while a tunnel is active.
///
/// Cadence is deliberately conservative: live stats every 2s, aggregate metrics
/// every 8s, VPN status every 10s, API RTT every 15s and tunnel latency every
/// 30s. Requests never overlap, and no value is invented when a call fails.
class TunnelMetricsService extends ChangeNotifier {
  TunnelMetricsService({required this.api, required this.engine});

  final ApiClient api;
  final VlessEngine engine;

  VpnMetricsResponse? _metrics;
  LiveStats? _live;
  VpnStatusResponse? _status;
  int? _apiLatencyMs;
  int? _tunnelLatencyMs;
  DateTime? _updatedAt;
  String? _error;

  Timer? _timer;
  int _tick = 0;
  bool _running = false;
  bool _liveBusy = false;
  bool _metricsBusy = false;
  bool _statusBusy = false;
  bool _pingBusy = false;
  bool _tunnelLatencyBusy = false;
  bool _disposed = false;

  VpnMetricsResponse? get metrics => _metrics;
  LiveStats? get live => _live;
  VpnStatusResponse? get status => _status;
  int? get apiLatencyMs => _apiLatencyMs;
  int? get tunnelLatencyMs => _tunnelLatencyMs;
  DateTime? get updatedAt => _updatedAt;
  String? get error => _error;
  bool get running => _running;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void start() {
    if (_running) return;
    _running = true;
    _tick = 0;
    unawaited(_refreshLive());
    unawaited(_refreshMetrics());
    unawaited(_refreshStatus());
    unawaited(_refreshPing());
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _onTick());
    _notify();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _running = false;
    _notify();
  }

  void reset() {
    _metrics = null;
    _live = null;
    _status = null;
    _apiLatencyMs = null;
    _tunnelLatencyMs = null;
    _updatedAt = null;
    _error = null;
    _notify();
  }

  void _onTick() {
    _tick++;
    unawaited(_refreshLive());
    if (_tick % 4 == 0) unawaited(_refreshMetrics());
    if (_tick % 5 == 0) unawaited(_refreshStatus());
    if (_tick % 7 == 0) unawaited(_refreshPing());
    if (_tick % 15 == 0) unawaited(_refreshTunnelLatency());
  }

  Future<void> _refreshLive() async {
    if (_liveBusy) return;
    _liveBusy = true;
    try {
      final value = await api.live();
      _live = value;
      _updatedAt = DateTime.now();
      _error = null;
    } catch (_) {
      // Keep the last known values; never fabricate new ones.
    } finally {
      _liveBusy = false;
      _notify();
    }
  }

  Future<void> _refreshMetrics() async {
    if (_metricsBusy) return;
    _metricsBusy = true;
    try {
      _metrics = await api.vpnMetrics();
      _updatedAt = DateTime.now();
    } catch (_) {
      // Ignore transient failures.
    } finally {
      _metricsBusy = false;
      _notify();
    }
  }

  Future<void> _refreshStatus() async {
    if (_statusBusy) return;
    _statusBusy = true;
    try {
      _status = await api.vpnStatus();
    } catch (_) {
      // Ignore transient failures.
    } finally {
      _statusBusy = false;
      _notify();
    }
  }

  Future<void> _refreshPing() async {
    if (_pingBusy) return;
    _pingBusy = true;
    try {
      _apiLatencyMs = await api.ping();
    } finally {
      _pingBusy = false;
      _notify();
    }
  }

  Future<void> _refreshTunnelLatency() async {
    if (_tunnelLatencyBusy) return;
    _tunnelLatencyBusy = true;
    try {
      _tunnelLatencyMs = await engine.measureTunnelLatency();
    } finally {
      _tunnelLatencyBusy = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
