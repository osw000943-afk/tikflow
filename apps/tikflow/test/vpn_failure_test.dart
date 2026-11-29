import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tikflow/vpn/vpn_failure.dart';

void main() {
  test('maps native stage, domain and code from a PlatformException', () {
    final error = PlatformException(
      code: 'VPN_ERROR',
      message: 'Native operation failed (code 5)',
      details: {
        'stage': 'start',
        'domain': 'flutter_vless.native',
        'nativeCode': 5,
        'reason': 'Native operation failed (code 5)',
      },
    );

    final failure = VpnFailure.fromPlatformException(error);

    expect(failure.code, 'VPN_ERROR');
    expect(failure.stage, VpnStage.start);
    expect(failure.nativeCode, 5);
    expect(failure.domain, 'flutter_vless.native');
    expect(failure.detailLabel, contains('start · VPN_ERROR'));
    expect(failure.detailLabel, contains('flutter_vless.native/5'));
    expect(failure.toString(), isNot(contains('secret')));
  });

  test('permission failures are tagged with the permission stage', () {
    final failure = VpnFailure.fromPlatformException(PlatformException(
      code: 'VPN_PERMISSION_ERROR',
      message: 'Unable to save VPN preferences',
    ));

    expect(failure.stage, VpnStage.permission);
    expect(failure.message, contains('Network Extension'));
    expect(failure.requiresVpnPermission, isTrue);
  });

  test('NEVPNErrorConfigurationProviderFailed is tagged from native details',
      () {
    final failure = VpnFailure.fromPlatformException(PlatformException(
      code: 'VPN_PERMISSION_ERROR',
      message: 'Native operation failed (code 10)',
      details: {
        'stage': 'permission',
        'domain': 'NEVPNError',
        'nativeCode': 10,
        'nativeReason': 'vpnPermissionRequired',
      },
    ));

    expect(failure.requiresVpnPermission, isTrue);
    expect(failure.nativeCode, 10);
  });

  test('preparation codes map to their real stage', () {
    final failure = VpnFailure.fromPlatformException(PlatformException(
      code: 'INCOMPATIBLE_LOCAL_PROXY',
      message: 'Unable to prepare the local adapter',
      details: {'stage': 'prepare'},
    ));

    expect(failure.stage, VpnStage.prepare);
    expect(failure.message, contains('adapter'));
  });

  test('unknown errors never expose their raw text', () {
    final failure = vpnFailure(StateError('token=secret'));

    expect(failure.stage, VpnStage.unknown);
    expect(failure.message, isNot(contains('secret')));
    expect(failure.code, isNot(contains('secret')));
  });
}
