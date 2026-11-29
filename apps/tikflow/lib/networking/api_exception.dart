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
  bool get isDnsFailure => code == 'dns_failure';
  bool get isConnectionFailure => code == 'connection_failed';
  bool get isTlsFailure => code == 'tls_failure';
  bool get isInsecureTransport => code == 'insecure_transport';
  bool get isInvalidServerUrl => code == 'invalid_server_url';
  bool get isHttpHostNotAllowed => code == 'http_host_not_allowed';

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
      case 'http_401':
        return 'Phiên đăng nhập đã hết hạn hoặc thông tin xác thực không đúng.';
      case 'forbidden':
      case 'http_403':
        return 'Tài khoản không được cấp quyền sử dụng VPN (403).';
      case 'not_found':
      case 'http_404':
        return 'Không tìm thấy endpoint hoặc dữ liệu trên máy chủ (404).';
      case 'server_error':
        return 'Máy chủ gặp lỗi bên trong (${statusCode ?? 500}). Vui lòng thử lại.';
      case 'account_unavailable':
        return 'Tài khoản đã bị vô hiệu hoá hoặc thu hồi.';
      case 'network_error':
        return 'Lỗi mạng: không kết nối được đến máy chủ.';
      case 'dns_failure':
        return 'Không phân giải được tên miền máy chủ (DNS).';
      case 'connection_failed':
        return 'Không thiết lập được kết nối TCP tới máy chủ.';
      case 'tls_failure':
        return 'Không thiết lập được kết nối TLS. Chứng chỉ hoặc tên miền '
            'không hợp lệ; không bỏ qua xác thực chứng chỉ.';
      case 'timeout':
        return 'Máy chủ phản hồi quá lâu (timeout). Vui lòng thử lại.';
      case 'insecure_transport':
        return 'Kết nối HTTP chưa được xác nhận rủi ro. Vui lòng bật HTTP '
            'trong cài đặt máy chủ và xác nhận cảnh báo trước khi dùng.';
      case 'invalid_server_url':
        return 'Địa chỉ API không hợp lệ. Nhập http://hostname:port hoặc '
            'https://hostname:port (có thể kèm base path).';
      case 'http_host_not_allowed':
        return 'iOS ATS không cho phép HTTP với hostname này. Hãy dùng HTTPS '
            'hoặc thêm domain vào NSExceptionDomains trong Info.plist khi build.';
      case 'invalid_json':
        return 'Máy chủ phản hồi dữ liệu không phải JSON hợp lệ.';
      case 'invalid_response':
        return 'Phản hồi từ máy chủ thiếu dữ liệu bắt buộc.';
      case 'invalid_device_id':
        return 'Mã thiết bị không hợp lệ.';
      case 'invalid_config':
        return 'Cấu hình VPN từ máy chủ không hợp lệ.';
      case 'not_ready':
        return 'Tài khoản hoặc máy chủ chưa sẵn sàng cho VPN.';
      default:
        final status = statusCode == null ? '' : 'HTTP $statusCode: ';
        final jsonHint = detail == 'invalid_json' ? ' (phản hồi không phải JSON)' : '';
        return '${status}Máy chủ trả lỗi: $code$jsonHint.';
    }
  }

  @override
  String toString() => 'ApiException(code: $code, status: $statusCode)';
}
