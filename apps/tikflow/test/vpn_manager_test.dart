import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tikflow/auth/token_store.dart';
import 'package:tikflow/networking/api_client.dart';
import 'package:tikflow/services/device_registration_service.dart';
import 'package:tikflow/services/tunnel_metrics_service.dart';
import 'package:tikflow/services/vpn_configuration_service.dart';
import 'package:tikflow/vpn/vless_engine.dart';
import 'package:tikflow/vpn/vpn_diagnostics.dart';
import 'package:tikflow/vpn/vpn_manager.dart';

void main() {
  late VpnManager manager;
  late VlessEngine engine;

  setUp(() {
    final diagnostics = VpnDiagnostics();
    final api = ApiClient(
      httpClient: MockClient((_) async => http.Response('{}', 200)),
    );
    final store = InMemoryTokenStore();
    engine = VlessEngine(diagnostics: diagnostics);
    manager = VpnManager(
      api: api,
      tokenStore: store,
      configService: VpnConfigurationService(api: api),
      deviceService: DeviceRegistrationService(api: api, tokenStore: store),
      metrics: TunnelMetricsService(api: api, engine: engine),
      engine: engine,
      diagnostics: diagnostics,
    );
  });

  tearDown(() {
    if (manager.engine != null) manager.dispose();
    engine.dispose();
  });

  test('engine is assigned before the manager is exposed to the UI', () {
    expect(manager.engine, isNotNull);
    expect(manager.engine, same(engine));
    expect(manager.phase, VpnPhase.disconnected);
  });

  test('a null engine never throws a late initialization error', () async {
    manager.engine = null;

    expect(manager.phase, VpnPhase.disconnected);
    final connected = await manager.connect();

    expect(connected, isFalse);
    expect(manager.error, contains('chưa được khởi tạo'));
    expect(manager.errorDetail, contains('engine-unavailable'));
  });

  test('disconnect and teardown tolerate a null engine', () async {
    manager.engine = null;

    await manager.disconnect();
    await manager.teardown();

    expect(manager.engine, isNull);
  });

  test('dispose clears the engine reference', () {
    manager.dispose();
    expect(manager.engine, isNull);
  });
}
