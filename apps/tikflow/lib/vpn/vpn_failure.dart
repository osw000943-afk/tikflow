import 'package:flutter/services.dart';

/// Ordered lifecycle stages used by every layer of the VPN stack.
enum VpnStage {
  config,
  initialize,
  permission,
  prepare,
  start,
  handshake,
  establishment,
  traffic,
  termination,
  stop,
  unknown;

  static VpnStage from(Object? value) {
    final text = value?.toString().toLowerCase() ?? '';
    for (final stage in VpnStage.values) {
      if (text == stage.name || text.contains(stage.name)) return stage;
    }
    return VpnStage.unknown;
  }
}

/// Typed VPN failure that preserves the failing stage and the underlying
/// native/platform code. It never carries a config, password, token or UUID.
class VpnFailure implements Exception {
  const VpnFailure({
    required this.code,
    required this.stage,
    required this.message,
    this.domain,
    this.nativeCode,
    this.reason,
    this.requiresVpnPermission = false,
  });

  final String code;
  final VpnStage stage;
  final String message;

  /// Native error domain (for example `VPN` or `flutter_vless.native`).
  final String? domain;

  /// Native OS error code, when the platform supplied one.
  final int? nativeCode;

  /// Sanitized, allow-listed native reason. Never raw NSError text.
  final String? reason;

  /// True for NEVPNErrorConfigurationProviderFailed / permission-denied, so
  /// the UI can ask the user to approve the VPN configuration in Settings.
  final bool requiresVpnPermission;

  factory VpnFailure.fromPlatformException(PlatformException error) {
    final raw = error.details;
    final Map<Object?, Object?> details = raw is Map
        ? Map<Object?, Object?>.from(raw)
        : const <Object?, Object?>{};
    final code = error.code;
    final stage = VpnStage.from(
      details['stage'] ?? _stageHintForCode(code),
    );
    final native = details['nativeCode'];
    final reason = details['reason']?.toString();
    return VpnFailure(
      code: code,
      stage: stage,
      domain: details['domain']?.toString(),
      nativeCode: native is int ? native : null,
      reason: (reason == null || reason.isEmpty) ? error.message : reason,
      requiresVpnPermission:
          details['nativeReason'] == 'vpnPermissionRequired' ||
              code == 'VPN_PERMISSION_ERROR',
      message: _messageFor(code, stage),
    );
  }

  /// Short, user-visible diagnostic identity: `stage · code · domain/code`.
  String get detailLabel {
    final native = (domain != null && nativeCode != null)
        ? ' · $domain/$nativeCode'
        : '';
    return '${stage.name} · $code$native';
  }

  @override
  String toString() => 'VpnFailure($detailLabel: $message)';

  static Object _stageHintForCode(String code) {
    if (code.startsWith('VPN_PERMISSION') || code == 'CONTROL_EXTENSION_REQUIRED') {
      return 'permission';
    }
    if (code == 'INVALID_OPTIONS' || code == 'UNSUPPORTED_OPTION') {
      return 'initialize';
    }
    if (code == 'VPN_START_CANCELLED') return 'prepare';
    if (code == 'VPN_STOP_ERROR') return 'stop';
    if (code == 'INVALID_ARGUMENTS' || code == 'INVALID_VPN_ROUTING') {
      return 'prepare';
    }
    return 'start';
  }

  static String _messageFor(String code, VpnStage stage) {
    switch (code) {
      case 'VPN_PERMISSION_ERROR':
        return 'Cần cấp quyền VPN hoặc cấu hình Network Extension chưa hợp lệ. '
            'Vào Cài đặt > VPN để cho phép TikFlow, hoặc kiểm tra entitlements '
            'và provisioning profile.';
      case 'VPN_ROUTING_UNAVAILABLE':
        return 'Core Xray không hỗ trợ định tuyến VPN yêu cầu.';
      case 'INVALID_VPN_ROUTING':
        return 'Cấu hình định tuyến VPN do máy chủ cấp không hợp lệ.';
      case 'INCOMPATIBLE_LOCAL_PROXY':
        return 'Core từ chối adapter VPN cục bộ cho cấu hình này.';
      case 'CERTIFICATE_ASSETS_ERROR':
        return 'Không chuẩn bị được chứng chỉ cho Core Xray.';
      case 'PORT_ENVIRONMENT_ERROR':
        return 'Cổng listen cục bộ xung đột hoặc không hợp lệ.';
      case 'CORE_CONFIG_ERROR':
        return 'Core Xray từ chối cấu hình VPN trước khi khởi động.';
      case 'VPN_KEYCHAIN_ERROR':
        return 'Không lưu được cấu hình VPN trong Keychain dùng chung.';
      case 'VPN_START_CANCELLED':
        return 'Yêu cầu kết nối bị thay thế bởi một yêu cầu khác.';
      case 'VPN_STOP_ERROR':
        return 'Không tắt được chế độ khôi phục VPN đã lưu.';
      case 'INVALID_ARGUMENTS':
        return 'Tham số khởi động VPN không hợp lệ.';
      case 'INVALID_OPTIONS':
      case 'UNSUPPORTED_OPTION':
      case 'CONTROL_EXTENSION_REQUIRED':
        return 'Tuỳ chọn VPN không được backend hỗ trợ.';
      case 'INCOMPATIBLE_ROUTING':
        return 'Ứng dụng không cho phép loại trừ route hệ thống.';
      case 'VPN_ERROR':
      case 'PROXY_ONLY_ERROR':
        final label = stage == VpnStage.unknown ? 'start' : stage.name;
        return 'Khởi động tunnel thất bại ở giai đoạn $label.';
      default:
        return 'Lỗi VPN ($code) ở giai đoạn ${stage.name}.';
    }
  }
}

VpnFailure vpnFailure(Object error) {
  if (error is VpnFailure) return error;
  if (error is PlatformException) {
    return VpnFailure.fromPlatformException(error);
  }
  return VpnFailure(
    code: error.runtimeType.toString(),
    stage: VpnStage.unknown,
    message: 'Lỗi VPN không xác định. Vui lòng xem nhật ký chẩn đoán.',
  );
}
