import 'dart:io';

import 'api_exception.dart';

/// Maps low-level transport errors to stable API codes without ever exposing
/// the underlying message (which can contain credentials or URL details).
ApiException classifyNetworkFailure(Object error) {
  final text = error.toString().toLowerCase();
  if (error is HandshakeException ||
      text.contains('handshake') ||
      text.contains('certificate') ||
      text.contains('ssl') ||
      text.contains('tls')) {
    return const ApiException(code: 'tls_failure');
  }
  if (text.contains('failed host lookup') ||
      text.contains('name or service not known') ||
      text.contains('no such host')) {
    return const ApiException(code: 'dns_failure');
  }
  if (error is SocketException ||
      text.contains('connection refused') ||
      text.contains('network is unreachable') ||
      text.contains('connection reset')) {
    return const ApiException(code: 'connection_failed');
  }
  return const ApiException(code: 'network_error');
}

ApiException classifyTimeout() => const ApiException(code: 'timeout');
