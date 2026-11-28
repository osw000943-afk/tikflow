import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../auth/token_store.dart';
import '../core/app_config.dart';
import '../networking/api_client.dart';

/// Registers this installation with the backend before a VPN session starts.
///
/// The device id is a locally generated opaque identifier stored in the
/// Keychain. It is never the VPN UUID. The agent hash is a one-way hash of the
/// client name/version and contains no user or hardware identifiers.
class DeviceRegistrationService {
  DeviceRegistrationService({required this.api, required this.tokenStore});

  final ApiClient api;
  final TokenStore tokenStore;

  String? _registeredDeviceId;

  Future<String> ensureRegistered() async {
    final id = await tokenStore.deviceId();
    if (_registeredDeviceId == id) return id;

    await api.registerDevice(
      id: id,
      name: 'TikFlow iOS',
      platform: 'ios',
      kind: 'mobile',
      agentHash: _agentHash(),
      clientVersion: AppConfig.clientVersion,
    );
    _registeredDeviceId = id;
    return id;
  }

  void reset() => _registeredDeviceId = null;

  String _agentHash() {
    final source = 'tikflow-ios/${AppConfig.clientVersion}';
    final digest = sha256.convert(utf8.encode(source)).toString();
    return digest.substring(0, 32);
  }
}
