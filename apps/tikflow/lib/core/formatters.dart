import 'package:intl/intl.dart';

/// Human-readable byte size, e.g. `1.2 GB`.
String formatBytes(num? bytes) {
  if (bytes == null) return '—';
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final digits = value >= 100 || unit == 0 ? 0 : (value >= 10 ? 1 : 2);
  return '${value.toStringAsFixed(digits)} ${units[unit]}';
}

/// Bytes per second rendered as a speed value.
String formatSpeed(num? bytesPerSecond) {
  if (bytesPerSecond == null) return '—';
  return '${formatBytes(bytesPerSecond)}/s';
}

/// Elapsed seconds rendered as `HH:MM:SS`.
String formatDuration(int? seconds) {
  if (seconds == null || seconds < 0) return '00:00:00';
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  return '${h.toString().padLeft(2, '0')}:'
      '${m.toString().padLeft(2, '0')}:'
      '${s.toString().padLeft(2, '0')}';
}

String formatLatency(int? ms) {
  if (ms == null || ms < 0) return '—';
  return '$ms ms';
}

String formatTimestamp(String? iso) {
  if (iso == null || iso.isEmpty) return '—';
  final parsed = DateTime.tryParse(iso)?.toLocal();
  if (parsed == null) return '—';
  return DateFormat('yyyy-MM-dd HH:mm').format(parsed);
}

String formatDate(String? iso) {
  if (iso == null || iso.isEmpty) return '—';
  final parsed = DateTime.tryParse(iso)?.toLocal();
  if (parsed == null) return '—';
  return DateFormat('yyyy-MM-dd').format(parsed);
}
