# TikFlow — private iOS VPN client

TikFlow is an iOS-only VPN client for **internal accounts only**. It is derived
from the `flutter_vless` Xray/V2Ray Flutter plugin and talks to the TikTunnel
control backend over HTTP or HTTPS. The compiled default is
`https://vn-hn.cldcode.host:23952`; the protocol, hostname, port and base path
can be changed and saved in the app's server settings.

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
- Server settings for HTTP/HTTPS, hostname, port and base path, persisted across
  restarts. WebSocket automatically uses `ws` for HTTP and `wss` for HTTPS.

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

Both `http://` and `https://` are accepted for `TIKFLOW_API_BASE_URL`:

```bash
flutter build ios --release \
  --dart-define=TIKFLOW_CLIENT_VERSION=1.0.0 \
  --dart-define=TIKFLOW_API_BASE_URL=https://vn-hn.cldcode.host:23952 \
  --build-name=1.0.0 --build-number=42
```

TLS is validated by iOS at all times: certificate validation is never disabled,
and a TLS error never causes a downgrade to HTTP.

### HTTP and iOS App Transport Security

ATS exceptions are read by iOS from the bundled `Info.plist` at build time and
cannot be added by the app at runtime. Therefore plain HTTP is only allowed for
hosts listed in `NSExceptionDomains` in `ios/Runner/Info.plist`; the same list
is mirrored by `TIKFLOW_ATS_HTTP_DOMAINS` in Dart and must be kept in sync.
`NSAllowsArbitraryLoads` stays off. For any other hostname, use HTTPS.

Using HTTP additionally requires the user to tick a risk acknowledgement and
confirm a dialog before saving. Saved settings are restored verbatim and the
app never changes the scheme on its own. Changing the endpoint logs the user
out so tokens from the old server are not sent to the new one.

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
- All REST modules, login/refresh, device registration, friend API, traffic
  statistics, health check, ping, upload/download, WebSocket and VPN management
  share one runtime [ServerConfig]; response bodies, tokens and passwords are
  never logged.

## License

Upstream `LICENSE`, `NOTICE`, `TRADEMARKS.md`, `AUTHORS` and per-dependency
licenses are retained. TikFlow changes are provided under the same MIT terms.
