import 'package:flutter_test/flutter_test.dart';
import 'package:tikflow/models/auth_models.dart';
import 'package:tikflow/models/metrics_models.dart';
import 'package:tikflow/models/vpn_models.dart';

void main() {
  group('LoginResponse', () {
    test('prefers access_token and reads nested user', () {
      final response = LoginResponse.fromJson({
        'ok': true,
        'role': 'friend',
        'access_token': 'access-1',
        'token': 'legacy-token',
        'refresh_token': 'refresh-1',
        'expires_in': 3600,
        'user': {
          'username': 'friend1',
          'display_name': 'Friend 1',
          'role': 'friend',
        },
      });

      expect(response.accessToken, 'access-1');
      expect(response.refreshToken, 'refresh-1');
      expect(response.role, 'friend');
      expect(response.user.username, 'friend1');
      expect(response.user.displayName, 'Friend 1');
      expect(response.isComplete, isTrue);
    });

    test('falls back to legacy token field', () {
      final response = LoginResponse.fromJson({
        'ok': true,
        'token': 'legacy-token',
        'refresh_token': 'refresh-1',
        'expires_in': 60,
      });

      expect(response.accessToken, 'legacy-token');
      expect(response.isComplete, isTrue);
    });
  });

  group('VpnConfigResponse', () {
    test('reads readiness and endpoint without exposing uuid in toString', () {
      final config = VpnConfigResponse.fromJson({
        'ok': true,
        'ready': true,
        'server_ready': true,
        'account_ready': true,
        'config_ready': true,
        'uri': 'vless://secret-uuid@host:23952?type=tcp#Name',
        'config': {
          'uuid': 'secret-uuid',
          'address': 'host',
          'port': 23952,
          'network': 'tcp',
          'security': 'none',
          'name': 'Friend',
          'mtu': 1400,
        },
        'mode': 'tcp',
      });

      expect(config.hasUsableUri, isTrue);
      expect(config.config?.port, 23952);
      expect(config.config.toString(), isNot(contains('secret-uuid')));
    });

    test('blocks when not ready', () {
      final config = VpnConfigResponse.fromJson({
        'ok': true,
        'ready': false,
        'config_ready': false,
        'uri': null,
      });

      expect(config.hasUsableUri, isFalse);
    });
  });

  group('VpnMetricsResponse', () {
    test('parses server-observed metrics and sessions', () {
      final metrics = VpnMetricsResponse.fromJson({
        'ok': true,
        'active': true,
        'tunnel_open': false,
        'used_upload': 10,
        'used_download': 20,
        'used_bytes': 30,
        'quota_bytes': 100,
        'remaining_bytes': 70,
        'up_bps': 1,
        'down_bps': 2,
        'total_bps': 3,
        'sessions': [
          {'id': 1, 'upload_bytes': 5, 'download_bytes': 6, 'status': 'open'}
        ],
        'server': {'api_latency_ms': 1.5, 'reachable': true, 'mode': 'tcp'},
      });

      expect(metrics.active, isTrue);
      expect(metrics.usedBytes, 30);
      expect(metrics.remainingBytes, 70);
      expect(metrics.sessions.single.id, 1);
      expect(metrics.server?.apiLatencyMs, 1.5);
    });
  });

  group('FriendAccount', () {
    test('ignores uuid/uri fields', () {
      final account = FriendAccount.fromJson({
        'ok': true,
        'user': {
          'username': 'friend1',
          'display_name': 'Friend 1',
          'enabled': true,
          'exhausted': false,
          'quota_bytes': 100,
          'used_upload': 10,
          'used_download': 20,
          'remaining_bytes': 70,
          'uuid': 'secret-uuid',
          'vless_uri': 'vless://secret-uuid@host',
        },
      });

      expect(account.username, 'friend1');
      expect(account.usedBytes, 30);
      expect(account.remainingBytes, 70);
    });
  });
}
