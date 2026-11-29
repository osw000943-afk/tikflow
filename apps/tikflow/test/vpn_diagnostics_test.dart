import 'package:flutter_test/flutter_test.dart';
import 'package:tikflow/vpn/vpn_diagnostics.dart';

void main() {
  test('keeps a bounded, ordered log', () {
    final diagnostics = VpnDiagnostics(limit: 3);
    diagnostics.add('initialize', 'begin');
    diagnostics.add('permission', 'ok');
    diagnostics.error('start', 'failed', code: 'VPN_ERROR');
    diagnostics.add('start', 'retry');

    expect(diagnostics.events.length, 3);
    expect(diagnostics.events.first.stage, 'permission');
    expect(diagnostics.events.last.status, 'retry');
    expect(
      diagnostics.events.any((event) => event.code == 'VPN_ERROR'),
      isTrue,
    );
  });

  test('event lines contain only stage, status, code and counters', () {
    final event = VpnDiagnosticEvent(
      at: DateTime(2026, 11, 29, 7, 30, 12),
      stage: 'start',
      status: 'failed',
      level: VpnDiagnosticLevel.error,
      code: 'VPN_ERROR',
      detail: 'native/5',
    );

    expect(event.line, contains('07:30:12'));
    expect(event.line, contains('ERROR start/failed'));
    expect(event.line, contains('[VPN_ERROR]'));
    expect(event.line, contains('native/5'));
  });

  test('clear removes every event', () {
    final diagnostics = VpnDiagnostics();
    diagnostics.add('config', 'begin');
    diagnostics.clear();
    expect(diagnostics.events, isEmpty);
  });
}
