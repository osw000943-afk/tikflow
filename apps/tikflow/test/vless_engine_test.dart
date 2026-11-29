import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_vless/flutter_vless.dart';
import 'package:tikflow/vpn/vless_engine.dart';
import 'package:tikflow/vpn/vpn_diagnostics.dart';
import 'package:tikflow/vpn/vpn_failure.dart';

class FakeVlessPlatform extends VlessPlatform {
  void Function(VlessStatus status)? listener;
  bool permission = true;
  bool routingCapability = true;
  Object? startError;
  VlessSharedTrafficStats? sharedStats;
  final List<VpnRoutingOptions?> starts = <VpnRoutingOptions?>[];

  @override
  Future<void> initializeVless({
    required void Function(VlessStatus status) onStatusChanged,
    required String notificationIconResourceType,
    required String notificationIconResourceName,
    required String providerBundleIdentifier,
    required String groupIdentifier,
    String? keychainAccessGroup,
    VlessOptions? options,
  }) async {
    listener = onStatusChanged;
  }

  @override
  Future<bool> requestPermission() async => permission;

  @override
  Future<VlessCapabilities> getCapabilities() async =>
      const VlessCapabilities(optionsVersion: 1);

  @override
  Future<VlessCoreCapabilities> getCoreCapabilities() async =>
      VlessCoreCapabilities(vpnRouting: routingCapability);

  @override
  Future<VlessSharedTrafficStats?> sharedTrafficStats({
    required String groupIdentifier,
  }) async =>
      sharedStats;

  @override
  Future<void> startVless({
    required String remark,
    required String config,
    required String notificationDisconnectButtonName,
    List<String>? blockedApps,
    List<String>? bypassSubnets,
    bool proxyOnly = false,
    String? geoAssetsDirectory,
    String? certificateAssetsDirectory,
    AndroidDnsPolicy androidDnsPolicy = AndroidDnsPolicy.config,
    String? androidDnsProxyOutboundTag,
    VpnRoutingOptions? vpnRouting,
  }) async {
    starts.add(vpnRouting);
    final error = startError;
    if (error != null) throw error;
  }

  @override
  Future<void> stopVless() async {}

  void emit(VlessConnectionState state) {
    listener?.call(VlessStatus(state: state.wireName));
  }
}

const validConfig = '{"outbounds":[{"protocol":"vless","tag":"proxy"}]}';

void main() {
  final original = VlessPlatform.instance;
  late FakeVlessPlatform fake;
  late VpnDiagnostics diagnostics;
  late VlessEngine engine;

  setUp(() {
    fake = FakeVlessPlatform();
    VlessPlatform.instance = fake;
    diagnostics = VpnDiagnostics();
    engine = VlessEngine(diagnostics: diagnostics);
  });

  tearDown(() {
    VlessPlatform.instance = original;
    engine.dispose();
    diagnostics.dispose();
  });

  Future<void> connect() => engine.connect(
        xrayConfig: validConfig,
        remark: 'TikFlow',
      );

  test('does not report connected until the provider emits CONNECTED', () async {
    await connect();

    expect(fake.starts.length, 1);
    expect(engine.phase, VpnPhase.connecting);

    fake.emit(VlessConnectionState.connected);
    expect(engine.phase, VpnPhase.connected);
    expect(
      diagnostics.events.any((e) => e.stage == 'establishment'),
      isTrue,
    );
  });

  test('native start failures become typed failures with stage and code',
      () async {
    fake.startError = PlatformException(
      code: 'VPN_ERROR',
      message: 'Native operation failed (code 5)',
      details: {'stage': 'start', 'domain': 'VPN', 'nativeCode': 5},
    );

    await expectLater(connect(), throwsA(isA<VpnFailure>()));

    expect(engine.phase, VpnPhase.error);
    expect(engine.lastFailure?.code, 'VPN_ERROR');
    expect(engine.lastFailure?.stage, VpnStage.start);
    expect(engine.lastFailure?.nativeCode, 5);
    expect(engine.lastError, isNot(contains('Native operation failed')));
    expect(
      diagnostics.events.any((e) => e.level == VpnDiagnosticLevel.error),
      isTrue,
    );
  });

  test('permission denial is reported as a permission-stage failure', () async {
    fake.permission = false;

    await expectLater(
      connect(),
      throwsA(isA<VpnFailure>()
          .having((failure) => failure.stage, 'stage', VpnStage.permission)
          .having((failure) => failure.code, 'code', 'VPN_PERMISSION_ERROR')),
    );
    expect(fake.starts, isEmpty);
  });

  test('routing intent is only sent to a Core that supports it', () async {
    fake.routingCapability = false;

    await connect();

    expect(fake.starts.single, isNull);
    expect(
      diagnostics.events.any((e) => e.status == 'routing-ordinary'),
      isTrue,
    );
  });

  test('App Group counters are used only while the tunnel is connected',
      () async {
    fake.sharedStats = VlessSharedTrafficStats(
      bytesIn: 1200,
      bytesOut: 340,
      updatedAt: DateTime.now().toUtc(),
    );

    await connect();
    fake.emit(VlessConnectionState.connected);
    await Future<void>.delayed(Duration.zero);

    expect(engine.downloadBytes, 1200);
    expect(engine.uploadBytes, 340);

    fake.emit(VlessConnectionState.disconnected);
    expect(engine.downloadBps, 0);
    expect(engine.uploadBps, 0);
  });
}
