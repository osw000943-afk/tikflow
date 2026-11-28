import 'json_utils.dart';

class AuthUser {
  const AuthUser({
    required this.username,
    required this.displayName,
    required this.role,
  });

  final String username;
  final String displayName;
  final String role;

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    final username = readString(json, 'username') ?? '';
    return AuthUser(
      username: username,
      displayName: readString(json, 'display_name') ?? username,
      role: readString(json, 'role') ?? 'friend',
    );
  }

  Map<String, dynamic> toJson() => {
        'username': username,
        'display_name': displayName,
        'role': role,
      };
}

class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.role,
    required this.user,
  });

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
  final String role;
  final AuthUser user;

  bool get isExpired => DateTime.now().isAfter(expiresAt);

  AuthSession copyWith({
    String? accessToken,
    String? refreshToken,
    DateTime? expiresAt,
    String? role,
    AuthUser? user,
  }) {
    return AuthSession(
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      expiresAt: expiresAt ?? this.expiresAt,
      role: role ?? this.role,
      user: user ?? this.user,
    );
  }
}

class LoginResponse {
  const LoginResponse({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresIn,
    required this.role,
    required this.user,
  });

  final String accessToken;
  final String refreshToken;
  final int expiresIn;
  final String role;
  final AuthUser user;

  /// Prefers `access_token`, falls back to legacy `token`.
  factory LoginResponse.fromJson(Map<String, dynamic> json) {
    final access = readString(json, 'access_token') ??
        readString(json, 'token') ??
        '';
    final refresh = readString(json, 'refresh_token') ?? '';
    final userJson = readMap(json, 'user') ?? const <String, dynamic>{};
    return LoginResponse(
      accessToken: access,
      refreshToken: refresh,
      expiresIn: readInt(json, 'expires_in') ?? 3600,
      role: readString(json, 'role') ?? readString(userJson, 'role') ?? 'friend',
      user: AuthUser.fromJson(userJson),
    );
  }

  bool get isComplete => accessToken.isNotEmpty && refreshToken.isNotEmpty;
}

class MeResponse {
  const MeResponse({
    required this.role,
    required this.username,
    required this.displayName,
    required this.expiresIn,
    required this.user,
  });

  final String role;
  final String username;
  final String displayName;
  final int expiresIn;
  final AuthUser user;

  factory MeResponse.fromJson(Map<String, dynamic> json) {
    final userJson = readMap(json, 'user') ?? const <String, dynamic>{};
    return MeResponse(
      role: readString(json, 'role') ?? readString(userJson, 'role') ?? 'friend',
      username: readString(json, 'username') ??
          readString(userJson, 'username') ??
          '',
      displayName: readString(json, 'display_name') ??
          readString(userJson, 'display_name') ??
          readString(json, 'username') ??
          '',
      expiresIn: readInt(json, 'expires_in') ?? 0,
      user: AuthUser.fromJson(userJson),
    );
  }
}
