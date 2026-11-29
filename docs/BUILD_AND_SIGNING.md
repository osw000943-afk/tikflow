# Build and sign TikFlow iOS

## 1. Toolchain

- macOS with Xcode 16 or newer.
- Flutter 3.50.1 (Dart 3.14).
- CocoaPods.
- For self-signing: your own Apple certificate and provisioning profiles with
  the **Packet Tunnel Provider** entitlement approved.

Bundle identifiers / capabilities:

| Target | Bundle id | Entitlements |
|---|---|---|
| Runner | `com.tikflow.app` | App Group `group.com.tikflow.app`, keychain group `$(AppIdentifierPrefix)com.tikflow.app.shared`, packet-tunnel-provider |
| XrayTunnel | `com.tikflow.app.XrayTunnel` | same App Group, same keychain group, packet-tunnel-provider |
| VlessControls | `com.tikflow.app.VlessControls` | same App Group, packet-tunnel-provider |

## 2. Flutter / native preparation

```bash
cd apps/tikflow
flutter pub get
flutter build ios --config-only --no-codesign \
  --build-name=1.0.0 --build-number=<BUILD>
cd ios
pod install --repo-update
xcodebuild -resolvePackageDependencies \
  -workspace Runner.xcworkspace -scheme Runner \
  -skipPackageUpdates -skipPackagePluginValidation \
  -skipPackageSignatureValidation
```

The local Swift package `../../ios/flutter_vless` supplies the tunnel-support
product and the pinned `XRay.xcframework`. The main plugin is integrated with
CocoaPods (`enable-swift-package-manager: false`), matching the upstream
example. Do not replace it with a sing-box profile.

## 3. TLS / ATS policy

The compiled default API base is `https://vn-hn.cldcode.host:23952`. The user
can change scheme, hostname, port and base path in the app; the saved choice is
restored on launch and is never silently switched.

- Both `http://` and `https://` are accepted by `TIKFLOW_API_BASE_URL`.
- HTTPS always uses the iOS system trust store. Certificate validation is never
  disabled or replaced with a trust-all policy, and a TLS failure never
  downgrades the connection to HTTP.
- `Info.plist` keeps `NSAllowsArbitraryLoads` off. It declares a domain-scoped
  exception for `vn-hn.cldcode.host` with
  `NSExceptionAllowsInsecureHTTPLoads=true` and a TLS 1.2 minimum. ATS
  exceptions are baked into the bundle at build time, so plain HTTP only works
  for hosts listed in `NSExceptionDomains` (mirrored by
  `TIKFLOW_ATS_HTTP_DOMAINS` in Dart). A different HTTP hostname is rejected
  with `http_host_not_allowed`; use HTTPS or add the domain before building.
- HTTP additionally requires the user to acknowledge the risk in the settings
  screen. It is unencrypted: do not use it on public networks or with sensitive
  credentials unless there is no other option.
- A valid HTTPS certificate must cover the configured hostname and be issued by
  a publicly trusted CA. A self-signed or localhost-only certificate fails with
  a TLS error; do not bypass validation to work around it.
- When re-signing the unsigned IPA, every provisioning profile used by Runner,
  XrayTunnel and VlessControls must actually grant the entitlements declared in
  their `.entitlements` files: `packet-tunnel-provider`,
  `group.com.tikflow.app`, and (Runner + XrayTunnel)
  `$(AppIdentifierPrefix)com.tikflow.app.shared`. A profile missing any of them
  makes `saveToPreferences()` or `startVPNTunnel()` fail on device.
- VPN diagnostics are stage-based and redacted. The Home screen displays the
  failing stage/native code and offers a log sheet; nothing sensitive is
  written to that log.

## 4. CI produces an unsigned IPA

The workflow archives with `CODE_SIGNING_ALLOWED=NO` and packs
`Runner.xcarchive/Products/Applications/Runner.app` into:

```
TikFlow-unsigned-<BUILD>.ipa
```

It also attaches `Runner-unsigned-<BUILD>.xcarchive.zip`,
`TikFlow-dSYM-<BUILD>.zip` and `SHA256SUMS-<BUILD>.txt`. No certificate or
provisioning profile is used or stored in CI.

## 5. Self-signing the unsigned IPA

Option A — re-sign with Xcode (simplest):

1. Unzip the IPA and open `Payload/Runner.app` in Xcode as a container.
2. Select your team on `Runner`, `XrayTunnel` and `VlessControls` with the
   matching bundle ids above, then archive and export.

Option B — re-sign on the command line:

```bash
unzip TikFlow-unsigned-<BUILD>.ipa -d resign
cp app.mobileprovision resign/Payload/Runner.app/embedded.mobileprovision
cp tunnel.mobileprovision resign/Payload/Runner.app/PlugIns/XrayTunnel.appex/embedded.mobileprovision
cp controls.mobileprovision resign/Payload/Runner.app/PlugIns/VlessControls.appex/embedded.mobileprovision

IDENTITY="iPhone Distribution: <Your Team> (<TEAMID>)"

# Sign embedded frameworks and extensions first, then the app.
find resign/Payload/Runner.app/Frameworks -name '*.framework' -maxdepth 1 -print0 2>/dev/null \
  | xargs -0 -I{} codesign --force --sign "$IDENTITY" --timestamp=none "{}"
codesign --force --sign "$IDENTITY" --timestamp=none \
  --entitlements XrayTunnel.entitlements \
  resign/Payload/Runner.app/PlugIns/XrayTunnel.appex
codesign --force --sign "$IDENTITY" --timestamp=none \
  --entitlements VlessControls.entitlements \
  resign/Payload/Runner.app/PlugIns/VlessControls.appex
codesign --force --sign "$IDENTITY" --timestamp=none \
  --entitlements Runner.entitlements resign/Payload/Runner.app

cd resign && zip -qr ../TikFlow-signed.ipa Payload
```

Use the entitlements files from `apps/tikflow/ios/Runner` and
`apps/tikflow/ios/XrayTunnel` (adjust bundle ids/team if needed). Verify with:

```bash
codesign -dv --verbose=4 TikFlow-signed.ipa 2>&1 | head
```

## 6. Verifying a build

- The unsigned IPA must contain `Payload/Runner.app/PlugIns/XrayTunnel.appex`.
- `Runner.xcarchive/dSYMs` must contain dSYMs for Runner and XrayTunnel.
- `SHA256SUMS-<BUILD>.txt` must list the generated artifacts.
- After signing, install on a physical iPhone, accept the VPN profile prompt,
  connect and verify traffic with `/api/vpn/metrics`.
