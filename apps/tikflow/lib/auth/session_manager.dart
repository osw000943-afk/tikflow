import 'package:flutter/foundation.dart';

import '../models/auth_models.dart';
import '../networking/api_client.dart';
import '../networking/api_exception.dart';
import 'token_store.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

/// Owns authentication state, token rotation and secure persistence.
class SessionManager extends ChangeNotifier {
  SessionManager({required this.api, required this.store});

  final ApiClient api;
  final TokenStore store;

  AuthStatus _status = AuthStatus.unknown;
  AuthSession? _session;
  bool _busy = false;
  String? _errorMessage;
  bool _disposed = false;

  AuthStatus get status => _status;
  AuthSession? get session => _session;
  bool get busy => _busy;
  bool get isAuthenticated => _status == AuthStatus.authenticated;
  String? get errorMessage => _errorMessage;

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// Restores a stored session, validating it against `/api/auth/me`.
  /// Refreshes expired access tokens once and logs out on revoked accounts.
  Future<void> bootstrap() async {
    final stored = await store.read();
    if (stored == null) {
      _status = AuthStatus.unauthenticated;
      _notify();
      return;
    }

    _session = AuthSession(
      accessToken: stored.accessToken,
      refreshToken: stored.refreshToken,
      expiresAt: stored.expiresAt,
      role: stored.role,
      user: AuthUser(
        username: stored.username,
        displayName: stored.displayName,
        role: stored.role,
      ),
    );
    api.accessToken = stored.accessToken;
    api.refreshCallback = _refreshTokens;

    try {
      final me = await api.me();
      if (me.role != 'friend') {
        await _clearLocal();
        _errorMessage = 'Tài khoản không được cấp quyền sử dụng VPN.';
        return;
      }
      _session = _session!.copyWith(
        role: me.role,
        user: AuthUser(
          username: me.username.isEmpty ? stored.username : me.username,
          displayName:
              me.displayName.isEmpty ? stored.displayName : me.displayName,
          role: me.role,
        ),
      );
      await _persist();
      _status = AuthStatus.authenticated;
    } on ApiException catch (error) {
      await _clearLocal();
      _errorMessage = error.userMessage;
    } catch (_) {
      await _clearLocal();
      _errorMessage = 'Không khôi phục được phiên đăng nhập.';
    } finally {
      _notify();
    }
  }

  Future<bool> login(String username, String password) async {
    if (_busy) return false;
    _busy = true;
    _errorMessage = null;
    _notify();

    try {
      final response = await api.login(username.trim(), password);
      if (!response.isComplete) {
        throw const ApiException(code: 'invalid_response');
      }
      if (response.role != 'friend') {
        throw const ApiException(code: 'forbidden');
      }

      final now = DateTime.now().toUtc();
      _session = AuthSession(
        accessToken: response.accessToken,
        refreshToken: response.refreshToken,
        expiresAt: now.add(Duration(seconds: response.expiresIn)),
        role: response.role,
        user: response.user,
      );
      api.accessToken = response.accessToken;
      api.refreshCallback = _refreshTokens;
      await _persist();
      _status = AuthStatus.authenticated;
      return true;
    } on ApiException catch (error) {
      _errorMessage = error.userMessage;
      return false;
    } catch (_) {
      _errorMessage = 'Đăng nhập thất bại. Vui lòng thử lại.';
      return false;
    } finally {
      _busy = false;
      _notify();
    }
  }

  Future<bool> _refreshTokens() async {
    final current = _session;
    if (current == null) return false;
    try {
      final rotated = await api.refresh(current.refreshToken);
      if (!rotated.isComplete || rotated.role != 'friend') return false;
      _session = AuthSession(
        accessToken: rotated.accessToken,
        refreshToken: rotated.refreshToken,
        expiresAt:
            DateTime.now().toUtc().add(Duration(seconds: rotated.expiresIn)),
        role: rotated.role,
        user: rotated.user,
      );
      api.accessToken = rotated.accessToken;
      await _persist();
      _notify();
      return true;
    } catch (_) {
      await _clearLocal();
      _errorMessage = 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.';
      _notify();
      return false;
    }
  }

  Future<void> logout({bool callServer = true}) async {
    if (callServer && api.accessToken != null) {
      try {
        await api.logout();
      } catch (_) {
        // Local logout must still succeed if the server is unreachable.
      }
    }
    await _clearLocal();
    _notify();
  }

  Future<void> _persist() async {
    final current = _session;
    if (current == null) return;
    await store.write(StoredSession(
      accessToken: current.accessToken,
      refreshToken: current.refreshToken,
      expiresAt: current.expiresAt,
      role: current.role,
      username: current.user.username,
      displayName: current.user.displayName,
    ));
  }

  Future<void> _clearLocal() async {
    _session = null;
    api.accessToken = null;
    api.refreshCallback = null;
    _status = AuthStatus.unauthenticated;
    await store.clear();
  }
}
