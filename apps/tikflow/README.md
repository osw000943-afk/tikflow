# TikFlow — private iOS VPN client

TikFlow is an iOS-only VPN client for **internal accounts only**. It is derived
from the `flutter_vless` Xray/V2Ray Flutter plugin and talks to the existing
TikTunnel control backend at `https://vn-hn.cldcode.host:23952` (HTTPS only).

The upstream engine, network extension, Xray runtime and all copyright / MIT
license notices are preserved. This app is not affiliated with, maintained by,
or endorsed by 13FOX Studio / tfox.dev.

## Product scope

Allowed:

- Login with an internal `friend` account issued by the backend.
- Tokens in the iOS Keychain, refresh-token rotation, session restore.
- Device registration before connect (stable opaque device id, not the VPN UUID).
- Backend-issued VLESS URI → Xray config → iOS Network Extension full tunnel.
- Real server metrics, device-side traffic counters, API RTT and tunnel latency.

Explicitly not implemented:

- Public registration, guest mode, free trial.
- Config import, manual server/UUID/DNS/routing edits, subscriptions.
- Android, macOS, Windows, Linux targets.
- Mock or fabricated API/VPN data in production.

## Directory layout

```
apps/tikflow/
  lib/
    main.dart, app.dart
    core/            config, theme, formatters
    models/          API models
    networking/      ApiClient, ApiException
    auth/            SessionManager, TokenStore (Keychain)
    services/        device registration, VPN config, metrics, speed, account
    vpn/             VlessEngine, VpnManager
    ui/              login, home, account, shared widgets
    Resources are under ios/Runner/Assets.xcassets
  ios/               Runner, XrayTunnel (Packet Tunnel), VlessControls, Podfile
  test/              unit tests (Dart)
  .github/workflows  at repository root
```

The upstream plugin, Swift package, `XRay.xcframework`, tunnel-support sources
and license files remain at the repository root.

## Requirements

- Flutter 3.50.1 / Dart 3.14 (see `FLUTTER_VERSION` in the CI workflow)
- Xcode 16+ on macOS, CocoaPods
- A signed physical iPhone for Network Extension testing
- Apple Developer team with the Packet Tunnel Provider entitlement approved

## Local development

```bash
cd apps/tikflow
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter run -d <device-id>
```

Debug and release builds use the same HTTPS base URL. There is no insecure
build flag and no HTTP fallback:

```bash
flutter build ios --release \
  --dart-define=TIKFLOW_CLIENT_VERSION=1.0.0 \
  --build-name=1.0.0 --build-number=42
```

A `TIKFLOW_API_BASE_URL` override is accepted only with an `https` scheme.
TLS is validated by iOS; certificate validation is never disabled. The server
must serve a publicly trusted certificate for `vn-hn.cldcode.host`.
See `docs/BUILD_AND_SIGNING.md` and `docs/TEST_REPORT.md` for the current
certificate status.

## CI / Release

`.github/workflows/ios-release.yml` runs on `macos-15` and produces an
**unsigned IPA** intended for local self-signing:

1. Flutter/Dart setup, `flutter pub get`, `flutter analyze`, `flutter test`.
2. iOS config generation, SwiftPM resolution, `pod install`.
3. `xcodebuild archive` with `CODE_SIGNING_ALLOWED=NO`.
4. `Runner.app` is packed into `Payload/` and zipped as `TikFlow-unsigned-<build>.ipa`.
5. dSYM archive, SHA256 checksums, artifact upload.
6. GitHub Release tagged `v1.0.0+BUILD_NUMBER` with commit list.

No signing secrets are required. See `docs/BUILD_AND_SIGNING.md` for how to
re-sign the unsigned IPA with your own certificate and provisioning profiles.

## Security notes

- Access/refresh tokens, user metadata and device id are stored in the iOS
  Keychain via `flutter_secure_storage`; never in `UserDefaults`.
- Password, UUID, access token and refresh token are never logged.
- Login failures are surfaced with backend error codes (`invalid_credentials`,
  `too_many_attempts`, `account_unavailable`, ...). No infinite login retry.
- Token refresh is performed once per `401` using backend rotation.
- A non-`friend` role is rejected before any VPN action.
- Backend readiness (`server_ready`, `account_ready`, `config_ready`) and device
  registration are enforced before the tunnel starts.
- "Connected" is only emitted from native packet-tunnel status events, never
  from the button press.

## License

Upstream `LICENSE`, `NOTICE`, `TRADEMARKS.md`, `AUTHORS` and per-dependency
licenses are retained. TikFlow changes are provided under the same MIT terms.
