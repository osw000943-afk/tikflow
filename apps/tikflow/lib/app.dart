import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'auth/session_manager.dart';
import 'auth/token_store.dart';
import 'core/app_config.dart';
import 'core/theme.dart';
import 'networking/api_client.dart';
import 'networking/server_config.dart';
import 'networking/server_config_store.dart';
import 'networking/server_settings_controller.dart';
import 'networking/websocket_client.dart';
import 'services/device_registration_service.dart';
import 'services/friend_service.dart';
import 'services/server_status_service.dart';
import 'services/speed_monitor.dart';
import 'services/tunnel_metrics_service.dart';
import 'services/vpn_configuration_service.dart';
import 'ui/auth_gate.dart';
import 'vpn/vless_engine.dart';
import 'vpn/vpn_diagnostics.dart';
import 'vpn/vpn_manager.dart';

class TikFlowApp extends StatelessWidget {
  const TikFlowApp({
    super.key,
    this.initialServerConfig,
    this.serverConfigStore,
  });

  final ServerConfig? initialServerConfig;
  final ServerConfigStore? serverConfigStore;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<ServerConfigStore>(
          create: (_) => serverConfigStore ?? SecureServerConfigStore(),
        ),
        Provider<ApiClient>(
          create: (_) => ApiClient(config: initialServerConfig),
          dispose: (_, client) => client.close(),
        ),
        Provider<WebSocketClient>(
          create: (_) => WebSocketClient(config: initialServerConfig),
          dispose: (_, client) => unawaited(client.close()),
        ),
        ChangeNotifierProvider<ServerSettingsController>(
          create: (ctx) => ServerSettingsController(
            store: ctx.read<ServerConfigStore>(),
            api: ctx.read<ApiClient>(),
            webSocket: ctx.read<WebSocketClient>(),
            initialConfig: initialServerConfig,
          ),
        ),
        Provider<TokenStore>(create: (_) => SecureTokenStore()),
        ChangeNotifierProvider<SessionManager>(
          create: (ctx) => SessionManager(
            api: ctx.read<ApiClient>(),
            store: ctx.read<TokenStore>(),
          ),
        ),
        ChangeNotifierProvider<ServerStatusService>(
          create: (ctx) => ServerStatusService(api: ctx.read<ApiClient>()),
        ),
        Provider<FriendService>(
          create: (ctx) => FriendService(api: ctx.read<ApiClient>()),
        ),
        Provider<SpeedMonitor>(
          create: (ctx) => SpeedMonitor(api: ctx.read<ApiClient>()),
        ),
        ChangeNotifierProvider<VpnDiagnostics>(
          create: (_) => VpnDiagnostics(),
        ),
        ChangeNotifierProvider<VlessEngine>(
          create: (ctx) => VlessEngine(diagnostics: ctx.read<VpnDiagnostics>()),
        ),
        Provider<VpnConfigurationService>(
          create: (ctx) => VpnConfigurationService(api: ctx.read<ApiClient>()),
        ),
        Provider<DeviceRegistrationService>(
          create: (ctx) => DeviceRegistrationService(
            api: ctx.read<ApiClient>(),
            tokenStore: ctx.read<TokenStore>(),
          ),
        ),
        ChangeNotifierProvider<TunnelMetricsService>(
          create: (ctx) => TunnelMetricsService(
            api: ctx.read<ApiClient>(),
            engine: ctx.read<VlessEngine>(),
          ),
        ),
        ChangeNotifierProvider<VpnManager>(
          create: (ctx) => VpnManager(
            api: ctx.read<ApiClient>(),
            tokenStore: ctx.read<TokenStore>(),
            configService: ctx.read<VpnConfigurationService>(),
            deviceService: ctx.read<DeviceRegistrationService>(),
            metrics: ctx.read<TunnelMetricsService>(),
            engine: ctx.read<VlessEngine>(),
            diagnostics: ctx.read<VpnDiagnostics>(),
          ),
        ),
      ],
      child: MaterialApp(
        title: AppConfig.appName,
        debugShowCheckedModeBanner: false,
        theme: TikFlowTheme.dark(),
        locale: const Locale('vi'),
        supportedLocales: const [Locale('vi'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const AuthGate(),
      ),
    );
  }
}
