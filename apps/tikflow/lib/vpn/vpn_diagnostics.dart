import 'package:flutter/foundation.dart';

enum VpnDiagnosticLevel { info, warning, error }

/// One bounded, redacted lifecycle event. Callers pass stages, statuses and
/// codes only — never a URL, token, password, UUID or raw native message.
class VpnDiagnosticEvent {
  const VpnDiagnosticEvent({
    required this.at,
    required this.stage,
    required this.status,
    required this.level,
    this.code,
    this.detail,
  });

  final DateTime at;
  final String stage;
  final String status;
  final VpnDiagnosticLevel level;
  final String? code;
  final String? detail;

  String get line {
    final time =
        '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}:${at.second.toString().padLeft(2, '0')}';
    final suffix = code == null ? '' : ' [$code]';
    final extra = detail == null ? '' : ' $detail';
    return '$time ${level.name.toUpperCase()} $stage/$status$suffix$extra';
  }
}

/// In-memory diagnostic ring shared by the app, the engine and the UI.
///
/// It deliberately does not persist secrets and is capped so a broken tunnel
/// cannot grow the log without bound.
class VpnDiagnostics extends ChangeNotifier {
  VpnDiagnostics({this.limit = 200});

  final int limit;
  final List<VpnDiagnosticEvent> _events = <VpnDiagnosticEvent>[];
  bool _disposed = false;

  List<VpnDiagnosticEvent> get events => List<VpnDiagnosticEvent>.unmodifiable(_events);

  void add(
    String stage,
    String status, {
    String? code,
    String? detail,
    VpnDiagnosticLevel level = VpnDiagnosticLevel.info,
  }) {
    _events.add(VpnDiagnosticEvent(
      at: DateTime.now(),
      stage: stage,
      status: status,
      level: level,
      code: code,
      detail: detail,
    ));
    while (_events.length > limit) {
      _events.removeAt(0);
    }
    _notify();
  }

  void error(String stage, String status, {String? code, String? detail}) {
    add(stage, status,
        code: code, detail: detail, level: VpnDiagnosticLevel.error);
  }

  void clear() {
    if (_events.isEmpty) return;
    _events.clear();
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
