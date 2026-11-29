import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tikflow/core/app_config.dart';
import 'package:tikflow/networking/server_config.dart';

void main() {
  test('ATS uses domain-scoped HTTP exceptions only', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();

    expect(plist, contains('<key>NSAppTransportSecurity</key>'));
    expect(
      RegExp(r'<key>NSAllowsArbitraryLoads</key>\s*<false/>').hasMatch(plist),
      isTrue,
      reason: 'global arbitrary loads must stay disabled',
    );
    expect(
      RegExp(r'<key>NSAllowsArbitraryLoads</key>\s*<true/>').hasMatch(plist),
      isFalse,
    );
    expect(plist, contains('<key>NSExceptionDomains</key>'));
    expect(plist, contains('<key>NSExceptionAllowsInsecureHTTPLoads</key>'));
    expect(plist, contains('TLSv1.2'));
    for (final domain in AppConfig.atsHttpDomains) {
      expect(plist, contains('<key>$domain</key>'),
          reason: '$domain must have a matching build-time ATS exception');
    }
  });

  test('the compiled default URL is a valid http or https endpoint', () {
    final config = ServerConfig.parse(AppConfig.apiBaseUrl);
    expect(
      config.scheme == ApiScheme.http || config.scheme == ApiScheme.https,
      isTrue,
    );
    expect(config.host, isNotEmpty);
  });
}
