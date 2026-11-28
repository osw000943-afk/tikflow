import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class StoredSession {
  const StoredSession({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.role,
    required this.username,
    required this.displayName,
  });

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
  final String role;
  final String username;
  final String displayName;
}

/// Persists session secrets in the iOS Keychain. Tokens are never written to
/// UserDefaults or logs.
abstract class TokenStore {
  Future<StoredSession?> read();

  Future<void> write(StoredSession session);

  Future<void> clear();

  /// Stable, backend-compatible device identifier (`[A-Za-z0-9_-]{8,64}`).
  /// Never the VPN UUID.
  Future<String> deviceId();
}

class SecureTokenStore implements TokenStore {
  SecureTokenStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
            );

  final FlutterSecureStorage _storage;

  static const _kAccess = 'tikflow.access_token';
  static const _kRefresh = 'tikflow.refresh_token';
  static const _kExpires = 'tikflow.expires_at';
  static const _kRole = 'tikflow.role';
  static const _kUsername = 'tikflow.username';
  static const _kDisplayName = 'tikflow.display_name';
  static const _kDeviceId = 'tikflow.device_id';

  @override
  Future<StoredSession?> read() async {
    final access = await _storage.read(key: _kAccess);
    final refresh = await _storage.read(key: _kRefresh);
    if (access == null || access.isEmpty || refresh == null || refresh.isEmpty) {
      return null;
    }
    final expiresRaw = await _storage.read(key: _kExpires);
    final expiresAt =
        DateTime.tryParse(expiresRaw ?? '') ?? DateTime.now().toUtc();
    return StoredSession(
      accessToken: access,
      refreshToken: refresh,
      expiresAt: expiresAt,
      role: await _storage.read(key: _kRole) ?? 'friend',
      username: await _storage.read(key: _kUsername) ?? '',
      displayName: await _storage.read(key: _kDisplayName) ?? '',
    );
  }

  @override
  Future<void> write(StoredSession session) async {
    await _storage.write(key: _kAccess, value: session.accessToken);
    await _storage.write(key: _kRefresh, value: session.refreshToken);
    await _storage.write(
        key: _kExpires, value: session.expiresAt.toUtc().toIso8601String());
    await _storage.write(key: _kRole, value: session.role);
    await _storage.write(key: _kUsername, value: session.username);
    await _storage.write(key: _kDisplayName, value: session.displayName);
  }

  @override
  Future<void> clear() async {
    // Keep the device id so the same installation keeps its registered identity.
    await _storage.delete(key: _kAccess);
    await _storage.delete(key: _kRefresh);
    await _storage.delete(key: _kExpires);
    await _storage.delete(key: _kRole);
    await _storage.delete(key: _kUsername);
    await _storage.delete(key: _kDisplayName);
  }

  @override
  Future<String> deviceId() async {
    final existing = await _storage.read(key: _kDeviceId);
    if (existing != null && RegExp(r'^[A-Za-z0-9_-]{8,64}$').hasMatch(existing)) {
      return existing;
    }
    final generated = _generateDeviceId();
    await _storage.write(key: _kDeviceId, value: generated);
    return generated;
  }

  String _generateDeviceId() {
    final random = Random.secure();
    final buffer = StringBuffer();
    for (var i = 0; i < 32; i++) {
      buffer.write(random.nextInt(16).toRadixString(16));
    }
    return buffer.toString();
  }
}

/// In-memory store for tests and previews. Not used in production.
class InMemoryTokenStore implements TokenStore {
  StoredSession? _session;
  final String _deviceId = 'test-device-0001';

  @override
  Future<void> clear() async => _session = null;

  @override
  Future<String> deviceId() async => _deviceId;

  @override
  Future<StoredSession?> read() async => _session;

  @override
  Future<void> write(StoredSession session) async => _session = session;
}
