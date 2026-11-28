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

The published API base is `http://vn-hn.cldcode.host:23952` (HTTP only).

- `Info.plist` contains a **domain-scoped** ATS exception for
  `vn-hn.cldcode.host`; ATS is not globally disabled.
- Release builds refuse HTTP unless explicitly built with
  `--dart-define=TIKFLOW_ALLOW_INSECURE_HTTP=true`.
- The UI displays a persistent warning when HTTP is in use.
- Before a public/production release, put a TLS reverse proxy in front of the
  control API and rebuild with `TIKFLOW_API_BASE_URL=https://...` without the
  insecure opt-in. Do not disable certificate validation.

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
