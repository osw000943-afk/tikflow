import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'server_config.dart';

/// Persistence for the server settings chosen by the user. Nothing here is a
/// secret, but the Keychain keeps the app's networking setup in one place and
/// avoids adding another plugin dependency.
abstract class ServerConfigStore {
  Future<ServerConfig?> read();

  Future<void> write(ServerConfig config);

  Future<void> clear();
}

class SecureServerConfigStore implements ServerConfigStore {
  SecureServerConfigStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const key = 'tikflow.server_config';

  @override
  Future<ServerConfig?> read() async {
    final raw = await _storage.read(key: key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return ServerConfig.fromJson(decoded.cast<String, dynamic>());
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(ServerConfig config) =>
      _storage.write(key: key, value: jsonEncode(config.toJson()));

  @override
  Future<void> clear() => _storage.delete(key: key);
}

/// In-memory store for tests and previews.
class InMemoryServerConfigStore implements ServerConfigStore {
  ServerConfig? _config;

  @override
  Future<ServerConfig?> read() async => _config;

  @override
  Future<void> write(ServerConfig config) async => _config = config;

  @override
  Future<void> clear() async => _config = null;
}
