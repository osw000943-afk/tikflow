import 'dart:async';

import 'package:flutter/material.dart';

import 'app.dart';
import 'core/tikflow_log.dart';
import 'networking/server_config.dart';
import 'networking/server_config_store.dart';
import 'ui/screens/startup_error_screen.dart';

/// Startup failures are recorded here so the root widget can replace the
/// whole app with a retryable error screen instead of a grey/red error view.
final ValueNotifier<String?> startupError = ValueNotifier<String?>(null);
final ValueNotifier<int> startupRetry = ValueNotifier<int>(0);

void _reportStartupError(Object error, StackTrace? stack, String source) {
  TikFlowLog.startup(
    'uncaught source=$source type=${error.runtimeType} message=$error',
  );
  if (stack != null) {
    TikFlowLog.startup(
      'stack=${stack.toString().split('\n').take(6).join(' | ')}',
    );
  }
  startupError.value = error.toString();
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.dumpErrorToConsole(details);
    _reportStartupError(details.exception, details.stack, 'flutter-error');
  };

  ErrorWidget.builder = (FlutterErrorDetails details) {
    _reportStartupError(details.exception, details.stack, 'error-widget');
    return StartupErrorScreen(
      message: details.exceptionAsString(),
      onRetry: () {
        startupError.value = null;
        startupRetry.value++;
      },
    );
  };

  runZonedGuarded<void>(
    () {
      runApp(const _StartupRoot());
    },
    (Object error, StackTrace stack) {
      _reportStartupError(error, stack, 'zone');
    },
  );
}

class _StartupRoot extends StatefulWidget {
  const _StartupRoot();

  @override
  State<_StartupRoot> createState() => _StartupRootState();
}

class _StartupRootState extends State<_StartupRoot> {
  ServerConfig? _config;
  ServerConfigStore? _store;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    startupRetry.addListener(_onRetry);
    _load();
  }

  void _onRetry() {
    if (!mounted) return;
    setState(() => _loading = true);
    unawaited(_load());
  }

  Future<void> _load() async {
    TikFlowLog.startup('loading persisted server configuration');
    try {
      final store = SecureServerConfigStore();
      ServerConfig? saved;
      try {
        saved = await store.read();
      } catch (error, stack) {
        // A broken Keychain read must not crash the UI: fall back to the
        // compiled default but keep the failure in the structured log.
        _reportStartupError(error, stack, 'config-read');
        startupError.value = null;
      }
      if (!mounted) return;
      setState(() {
        _config = saved;
        _store = store;
        _loading = false;
      });
    } catch (error, stack) {
      _reportStartupError(error, stack, 'startup-load');
      if (mounted) setState(() => _loading = false);
    }
  }

  void _retry() {
    startupError.value = null;
    startupRetry.value++;
  }

  @override
  void dispose() {
    startupRetry.removeListener(_onRetry);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: startupError,
      builder: (context, error, _) {
        if (error != null) {
          return StartupErrorScreen(message: error, onRetry: _retry);
        }
        if (_loading || _store == null) {
          return const MaterialApp(
            debugShowCheckedModeBanner: false,
            home: _StartupLoading(),
          );
        }
        return TikFlowApp(
          initialServerConfig: _config,
          serverConfigStore: _store,
        );
      },
    );
  }
}

class _StartupLoading extends StatelessWidget {
  const _StartupLoading();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    );
  }
}
