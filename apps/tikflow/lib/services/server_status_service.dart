import 'package:flutter/foundation.dart';

import '../networking/api_client.dart';
import '../networking/api_exception.dart';

class BackendHealth {
  const BackendHealth({
    required this.ok,
    required this.service,
    required this.apiVersion,
    required this.mode,
    required this.uptimeSeconds,
    required this.latencyMs,
  });

  final bool ok;
  final String service;
  final int apiVersion;
  final String mode;
  final int? uptimeSeconds;
  final int? latencyMs;

  factory BackendHealth.fromJson(
    Map<String, dynamic> json, {
    int? latencyMs,
  }) {
    return BackendHealth(
      ok: json['ok'] == true,
      service: json['service']?.toString() ?? 'unknown',
      apiVersion: (json['api_version'] as num?)?.toInt() ?? 0,
      mode: json['mode']?.toString() ?? 'unknown',
      uptimeSeconds: (json['uptime_s'] as num?)?.toInt(),
      latencyMs: latencyMs,
    );
  }
}

/// One-shot backend health/discovery checks used by the login screen.
class ServerStatusService extends ChangeNotifier {
  ServerStatusService({required this.api});

  final ApiClient api;

  BackendHealth? _health;
  bool _checking = false;
  String? _error;

  BackendHealth? get health => _health;
  bool get checking => _checking;
  String? get error => _error;

  Future<void> check() async {
    if (_checking) return;
    _checking = true;
    _error = null;
    notifyListeners();
    try {
      final stopwatch = Stopwatch()..start();
      final json = await api.health();
      stopwatch.stop();
      final health = BackendHealth.fromJson(
        json,
        latencyMs: stopwatch.elapsedMilliseconds,
      );
      if (!health.ok) {
        throw const ApiException(code: 'server_error');
      }
      _health = health;
    } on ApiException catch (error) {
      _health = null;
      _error = error.userMessage;
    } catch (_) {
      _health = null;
      _error = 'Không kiểm tra được trạng thái máy chủ.';
    } finally {
      _checking = false;
      notifyListeners();
    }
  }
}
