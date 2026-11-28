/// Normalized API failure. Never carries credentials or response bodies.
class ApiException implements Exception {
  const ApiException({
    required this.code,
    this.statusCode,
    this.detail,
  });

  final String code;
  final int? statusCode;
  final String? detail;

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isRateLimited => statusCode == 429 || code == 'too_many_attempts';
  bool get isNetworkError => code == 'network_error';
  bool get isTimeout => code == 'timeout';
  bool get isInsecureTransport => code == 'insecure_transport';

  String get userMessage {
    switch (code) {
      case 'invalid_credentials':
        return 'Sai tên đăng nhập hoặc mật khẩu.';
      case 'invalid_input':
        return 'Tên đăng nhập hoặc mật khẩu không hợp lệ.';
      case 'too_many_attempts':
        return 'Quá nhiều lần thử. Vui lòng đợi 15 phút rồi thử lại.';
      case 'rate_limited':
        return 'Máy chủ đang giới hạn yêu cầu. Vui lòng thử lại sau.';
      case 'invalid_refresh':
      case 'unauthorized':
        return 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.';
      case 'account_unavailable':
        return 'Tài khoản đã bị vô hiệu hoá hoặc thu hồi.';
      case 'forbidden':
        return 'Tài khoản không được cấp quyền sử dụng VPN.';
      case 'not_found':
        return 'Không tìm thấy dữ liệu trên máy chủ.';
      case 'network_error':
        return 'Không kết nối được máy chủ. Kiểm tra mạng và thử lại.';
      case 'timeout':
        return 'Máy chủ phản hồi quá lâu. Vui lòng thử lại.';
      case 'insecure_transport':
        return 'API chưa dùng HTTPS. Bản release cần bật TLS hoặc '
            'cờ TIKFLOW_ALLOW_INSECURE_HTTP có chủ đích.';
      case 'invalid_device_id':
        return 'Mã thiết bị không hợp lệ.';
      case 'invalid_config':
        return 'Cấu hình VPN từ máy chủ không hợp lệ.';
      case 'not_ready':
        return 'Tài khoản hoặc máy chủ chưa sẵn sàng cho VPN.';
      default:
        return 'Máy chủ trả lỗi (${statusCode ?? 'n/a'}: $code).';
    }
  }

  @override
  String toString() => 'ApiException(code: $code, status: $statusCode)';
}
