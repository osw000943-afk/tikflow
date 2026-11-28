import 'dart:math' as math;

import '../networking/api_client.dart';

class SpeedTestResult {
  const SpeedTestResult({
    required this.ok,
    required this.pingMs,
    required this.downloadMbps,
    required this.uploadMbps,
    required this.bytesUsed,
    required this.duration,
    this.note,
  });

  final bool ok;
  final int? pingMs;
  final double? downloadMbps;
  final double? uploadMbps;
  final int bytesUsed;
  final Duration duration;
  final String? note;

  static const SpeedTestResult failed = SpeedTestResult(
    ok: false,
    pingMs: null,
    downloadMbps: null,
    uploadMbps: null,
    bytesUsed: 0,
    duration: Duration.zero,
    note: 'Không thể chạy kiểm tra tốc độ.',
  );
}

/// On-demand speed test against the control API.
///
/// This measures the path to the API server, not VPN tunnel throughput. It is
/// only run when the user explicitly requests it.
class SpeedMonitor {
  SpeedMonitor({required this.api});

  final ApiClient api;
  bool _running = false;

  bool get running => _running;

  Future<SpeedTestResult> run({
    int downloadBytes = 2 * 1024 * 1024,
    int uploadBytes = 1 * 1024 * 1024,
  }) async {
    if (_running) return SpeedTestResult.failed;
    _running = true;
    final stopwatch = Stopwatch()..start();
    try {
      final ping = await api.ping();
      final download = await api.netDownload(downloadBytes);
      final upload = await api.netUpload(uploadBytes);
      stopwatch.stop();

      final totalBytes = (download?.bytes ?? 0) + (upload?.bytes ?? 0);
      if (download == null && upload == null) {
        return SpeedTestResult.failed;
      }

      return SpeedTestResult(
        ok: true,
        pingMs: ping,
        downloadMbps: _mbps(download?.bytes, download?.elapsed),
        uploadMbps: _mbps(upload?.bytes, upload?.elapsed),
        bytesUsed: totalBytes,
        duration: stopwatch.elapsed,
        note: 'Đo tới API server, không phải băng thông tunnel VPN.',
      );
    } finally {
      _running = false;
    }
  }

  double? _mbps(int? bytes, Duration? elapsed) {
    if (bytes == null || bytes <= 0) return null;
    if (elapsed == null || elapsed.inMicroseconds <= 0) return null;
    final seconds = elapsed.inMicroseconds / 1e6;
    final mbps = (bytes * 8) / seconds / 1e6;
    return math.max(0, mbps);
  }
}
