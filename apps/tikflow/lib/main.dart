import 'package:flutter/material.dart';

import 'app.dart';
import 'networking/server_config.dart';
import 'networking/server_config_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final store = SecureServerConfigStore();
  ServerConfig? saved;
  try {
    saved = await store.read();
  } catch (_) {
    // Keychain unavailable: fall back to the compiled-in default. The user's
    // saved choice is never silently replaced by a different scheme.
    saved = null;
  }

  runApp(TikFlowApp(initialServerConfig: saved, serverConfigStore: store));
}
