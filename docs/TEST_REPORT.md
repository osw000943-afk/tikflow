# TikFlow verification report

Date: 2026-11-28 (workspace clock). Environment: Linux, Flutter 3.50.1 / Dart
3.14.0 installed locally at `/tmp/flutter`; no macOS/Xcode/iOS device available
in this workspace. All results below are actual observed outputs. No mock was
used to claim a real VPN or backend session; mocks were used only in unit tests
for isolated logic.

## 0. HTTPS migration audit — 2026-11-29 (observed)

Actual probe results against `vn-hn.cldcode.host:23952`:

- DNS resolves to `117.5.211.146`; TCP connect and TLS 1.3 handshake succeed.
- The server certificate is **not valid**: `subject=CN=localhost`,
  `issuer=CN=TikTunnel Test CA`, SAN only `localhost`, `127.0.0.1`, `::1`.
  OpenSSL verifies `num=20 unable to get local issuer certificate` and
  `num=21 unable to verify the first certificate`; hostname verification for
  `vn-hn.cldcode.host` also fails. `curl` without `-k` fails with exit 60.
- With verification bypassed **for diagnosis only**, the HTTPS API works:
  `/health` -> 200 with `api_version:2`, `tls:true`, `ws_enabled:true`;
  `/api` -> 200 with `ws_path:/vpn`, `public_endpoint:wss://vn-hn.cldcode.host:23952`;
  bad login -> 401 `invalid_credentials`; `/api/vpn/config` -> 401 unauthorized.
  Plain HTTP now returns an empty reply.
- WebSocket upgrade probes over TLS at `/vpn`, `/friend`, `/ws` and `/api/ws`
  returned an empty reply without a valid session; no `101 Switching Protocols`
  was observed. WSS is therefore **not enabled** in the app.
- Consequence: the app reports a real TLS failure until the server installs a
  publicly trusted certificate covering `vn-hn.cldcode.host`. Certificate
  validation is not bypassed in the client, and there is no HTTP fallback.

## A. Static / Dart verification — PASS

```
cd apps/tikflow
flutter pub get      -> "Changed 72 dependencies!", no error
flutter analyze      -> "No issues found!" (exit 0)
flutter test         -> "All tests passed!" (21 tests, exit 0)
```

Tests cover: login token fallback, error mapping, one-shot 401 refresh retry,
network failure, session bootstrap/rotation/revocation/logout, role rejection,
VLESS→Xray config generation, readiness gating, device registration schema and
safe model parsing.

## B. Live backend contract (unauthenticated) — PASS (partial)

```
GET  /health                     -> 200 {"ok":true,"service":"tiktunnel-control","api_version":1,"mode":"tcp","web_enabled":true,"uptime_s":...}
GET  /api                        -> 200 {"ok":true,...,"endpoints":{"login":"POST /api/tikfl/login","refresh":"POST /api/auth/refresh","me":"GET /api/auth/me","config":"GET /api/vpn/config","status":"GET /api/vpn/status","metrics":"GET /api/vpn/metrics","live":"GET /api/friend/live","ping":"GET /api/net/ping",...}}
POST /api/tikfl/login (bad)      -> 401 {"ok":false,"error":"invalid_credentials"}
POST /api/auth/refresh (bogus)   -> 401 {"ok":false,"error":"invalid_refresh"}
GET  /api/vpn/config             -> 401 {"ok":false,"error":"unauthorized"}
GET  /api/vpn/status             -> 401 {"ok":false,"error":"unauthorized"}
GET  /api/vpn/metrics            -> 401 {"ok":false,"error":"unauthorized"}
GET  /api/auth/me                -> 401 {"ok":false,"error":"unauthorized"}
GET  /api/net/ping               -> 401 {"ok":false,"error":"unauthorized"}
GET  /api/friend/live            -> 401 {"ok":false,"error":"unauthorized"}
```

Backend source was cross-checked against `APP_API.md`, `API.md`,
`DEVICE_ACTIVITY.md`, `ARCHITECTURE.md`, `SECURITY.md` and
`control/server.js` / `control/db.js`. Important findings applied to the code:

- `/api/tikfl/login` returns both `token` and `access_token`; the client prefers
  `access_token` and falls back to `token`.
- Refresh rotation is one-time; rotated response has the same token shape.
- Device id must match `[A-Za-z0-9_-]{8,64}`; `agent_hash` must be 16–64
  alphanumeric characters. The generated 32-hex id and SHA-256-derived hash
  satisfy both. Bearer auth bypasses CSRF on device registration.
- Only role `friend` may use VPN endpoints; the client rejects other roles.
- `sessionFor()` returns null for disabled/revoked users, producing `401`.
- `/api/vpn/config` is the iOS source of truth; `full_tunnel` is a sing-box
  profile for other platforms and is intentionally ignored.

## C. Feature classification

| Item | Status | Evidence / blocker |
|---|---|---|
| Fork/clone upstream source, preserve license/NOTICE/TRADEMARKS | PASS | Full source in workspace; upstream files untouched |
| Rebrand bundle id / display name / icon / splash / theme | PASS | `com.tikflow.app`, `TikFlow`, generated AppIcon + LaunchImage; no `dev.tfox` in app sources |
| iOS-only project (App + Packet Tunnel + optional controls) | PASS | No Android/Windows/macOS targets in `apps/tikflow` |
| Internal-login-only UI (no register/guest/import) | PASS | `login_screen.dart`, `account_screen.dart`; no config UI |
| Keychain token storage, no plaintext password | PASS | `SecureTokenStore`, no password persistence; unit tests |
| Backend API integration (all documented endpoints) | PASS (code) | `ApiClient`; live unauth contract verified; authenticated calls BLOCKED (no account) |
| UUID from backend only | PASS | `VpnConfigurationService` parses `uri`; no local UUID generation; tests assert no UUID in logs/models |
| Device registration before connect | PASS (code) | `DeviceRegistrationService` + unit test; live call BLOCKED |
| VLESS URI → Xray config via flutter_vless engine | PASS (unit) | `vpn_configuration_service_test.dart` built Xray JSON from a backend-shaped URI |
| Network Extension / PacketTunnelProvider | PASS (source) | `apps/tikflow/ios/XrayTunnel` retained from upstream |
| Full tunnel on a real device | NOT TESTED | Requires signed physical iPhone; no macOS/Xcode/device here |
| Wi-Fi ↔ cellular, IPv4/IPv6, DNS, reconnect, traffic counters | NOT TESTED | Same device requirement |
| Real login success / refresh / logout / locked account against backend | BLOCKED | No internal account credentials were provided; no fake account created |
| Real metrics/status/metrics live calls | BLOCKED | Requires a valid bearer token |
| `GET /api/net/ping`, download/upload speed test live | BLOCKED | Requires friend session |
| iOS unsigned IPA build | BLOCKED (environment) | Linux workspace; workflow now archives with `CODE_SIGNING_ALLOWED=NO` and packs an unsigned IPA, but was not executed here |
| GitHub Actions build + Release + artifacts | NOT TESTED | Requires a GitHub remote/push and macOS runner |
| `flutter analyze` / `flutter test` in CI | PASS locally | Commands and outputs above |
| TLS for API | BLOCKED (backend) | Backend is HTTP-only; ATS exception is domain-scoped and release builds require explicit opt-in with warning |

## D. Known limitations / remaining issues

1. **HTTP transport**: credentials/tokens/UUID currently travel over plain
   HTTP. Release builds require `--dart-define=TIKFLOW_ALLOW_INSECURE_HTTP=true`
   and display a warning. A TLS reverse proxy is required before production
   use. This is a backend limitation, not silently ignored by the client.
2. **Signing profiles**: manual signing uses one profile for all three targets
   unless the optional tunnel/controls profile secrets are supplied. Wildcard
   or explicit profiles must be configured in the Apple Developer account.
3. **No device verification**: the native full-tunnel path is inherited from
   the upstream engine and has not been exercised on an iPhone in this
   environment. It must not be advertised as validated until a signed-device
   run produces logs and `/api/vpn/metrics` traffic.
4. **No real account**: no login success path, quota consumption, token
   revocation or account lockout could be executed against the production
   backend. The client logic is unit-tested and follows the documented schema.
5. **CI not executed**: the workflow is syntactically valid YAML and uses
   standard actions, but has not run on a GitHub macOS runner. It produces an
   unsigned IPA for local self-signing, as requested.

## E. Commands to finish verification on a Mac

```bash
cd apps/tikflow
flutter pub get && flutter analyze --no-fatal-infos && flutter test
flutter build ios --config-only --no-codesign --build-name=1.0.0 --build-number=<N>
cd ios && pod install --repo-update
# Open Runner.xcworkspace, select a real iPhone, set team on all 3 targets, Run.
# Accept VPN permission, login with an internal friend account, Connect.
# Verify metrics: curl -H "Authorization: Bearer <token>" \
#   http://vn-hn.cldcode.host:23952/api/vpn/metrics
```

## F. Dual HTTP/HTTPS upgrade — 2026-11-29

### Files changed

- `apps/tikflow/lib/core/app_config.dart` — default URL plus build-time ATS
  domain list; no HTTPS-only restriction.
- `apps/tikflow/lib/networking/server_config.dart` (new) — validated URL model
  (scheme/host/port/base path), `ws`/`wss` derivation, shared REST URI builder.
- `apps/tikflow/lib/networking/server_config_store.dart` (new) — Keychain
  persistence plus in-memory store for tests.
- `apps/tikflow/lib/networking/server_settings_controller.dart` (new) — applies
  and persists one config to REST and WebSocket clients; validates ATS host and
  explicit HTTP risk acceptance; reports endpoint changes requiring re-login.
- `apps/tikflow/lib/networking/network_errors.dart` (new) — shared, redacted
  network error classification.
- `apps/tikflow/lib/networking/websocket_client.dart` (new) — injectable socket
  boundary, derived scheme, bearer auth, heartbeat, bounded reconnect, timeout.
- `apps/tikflow/lib/networking/api_client.dart` — per-request shared config,
  HTTP only after confirmation, no scheme downgrade on TLS error, token-change
  callback for the WebSocket client.
- `apps/tikflow/lib/networking/api_exception.dart` — new `invalid_server_url`
  and `http_host_not_allowed` messages; HTTP message now asks for confirmation.
- `apps/tikflow/lib/main.dart`, `lib/app.dart` — load saved config before
  `runApp`, provide config/controller/WebSocket singletons.
- `apps/tikflow/lib/ui/screens/server_settings_screen.dart` (new) — HTTP/HTTPS,
  hostname, port, base path, live URL preview, risk checkbox + dialog.
- `apps/tikflow/lib/ui/screens/login_screen.dart`, `account_screen.dart` —
  settings entry points, active protocol display and HTTP warning.
- `apps/tikflow/ios/Runner/Info.plist` — domain-scoped ATS exception for
  `vn-hn.cldcode.host`, `NSAllowsArbitraryLoads=false`, TLS 1.2 minimum.
- `.github/workflows/ios-release.yml` — CI verifies the ATS keys and release
  notes no longer claim HTTPS-only.
- `apps/tikflow/README.md`, this report — behavior and limitations.

### Fixed issues

- HTTP base URLs were rejected with `insecure_transport` before any request.
- HTTPS was hardcoded in `AppConfig` and `ApiClient`; every module now reads the
  same runtime config (login, auth/refresh, registration, friend API, metrics,
  health, ping, upload/download, WebSocket, VPN management).
- No WebSocket client existed; the new one derives `ws`/`wss` from the same
  config instead of forcing WSS.
- Login screen hard-coded "HTTPS" status text and the account screen showed only
  the host from the compile-time URL.
- No ATS entry existed for plain HTTP, and there was no explicit risk consent.
- Rotated tokens were not propagated to any WebSocket authentication.

### Verification status

This workspace currently has no Flutter, Dart, Xcode or iOS device (unlike the
historical run in section A), so `flutter analyze`, `flutter test`, the IPA
archive and Debug/Release device runs could not be executed here. The
following unit tests were added for the CI/macOS runner:

- `apps/tikflow/test/server_config_test.dart` — both schemes, host/port/base
  path, URL rejection, `ws`/`wss`, ATS host scoping, persistence shape.
- `apps/tikflow/test/server_settings_controller_test.dart` — saved HTTP stays
  HTTP, apply/persist, risk consent, ATS host rejection, re-login signal, token
  sync, TLS failure without downgrade.
- `apps/tikflow/test/websocket_client_test.dart` — `ws`/`wss`, auth header,
  heartbeat, message forwarding, handshake timeout, reconnect/backoff and
  close.
- `apps/tikflow/test/ats_configuration_test.dart` — Info.plist keeps global
  arbitrary loads off and contains the domain-scoped exception.
- `apps/tikflow/test/api_client_test.dart` — HTTP after consent, TLS failure,
  and all modules sharing one base path.

Live backend cases 1–8 in the request require a controllable HTTP/HTTPS server
and a signed iPhone; they are not claimed here. The historical probe in
section 0 still applies: the shipped host has an invalid HTTPS certificate and
returned no plain HTTP reply, so real HTTP/HTTPS handshakes remain blocked by
the backend until its certificate is fixed. Certificate validation was not
weakened to make them pass.

### ATS limitation

iOS reads ATS exceptions from `Info.plist` when the app is built; it cannot add
an exception domain at runtime. For a user-supplied HTTP hostname outside the
build-time allowlist, the app refuses HTTP with `http_host_not_allowed` and asks
for HTTPS (or a rebuild with that domain added to `NSExceptionDomains`) instead
of enabling `NSAllowsArbitraryLoads`. HTTPS hostnames are unrestricted and keep
full system certificate validation.

## G. VPN connection failure diagnosis — 2026-11-29

### Audit results

Bundle identifiers, App Group, Keychain group and `NSExtensionPrincipalClass`
match across Dart (`AppConfig`), Info.plists, entitlements and `project.pbxproj`
(`com.tikflow.app`, `com.tikflow.app.XrayTunnel`, `group.com.tikflow.app`).
The main app, tunnel provider and controls each declare the entitlements they
use. The real failure surface is therefore runtime, not identifier wiring.

Confirmed defects fixed:

1. Native start/permission failures were collapsed to generic codes
   (`VPN_ERROR`, `INCOMPATIBLE_LOCAL_PROXY`) and `requestPermission` returned
   `false` for every error. A preference-save, Keychain or capability failure
   was indistinguishable from a user denial and produced the generic
   "Kiểm tra quyền VPN và mạng" message. The bridge now returns redacted
   `stage`, `domain`, `nativeCode`, `errorType` and `reason` metadata; a failed
   preference save is a `VPN_PERMISSION_ERROR` FlutterError, not `false`.
2. `TunnelPhysicalPathObserver.publish()` required all four scoped
   `NWPathMonitor` kinds before selecting any interface. One monitor that never
   fired made `initialSnapshot` time out (5 s) and aborted `startTunnel` even
   when Wi-Fi/cellular had a satisfied path. It now publishes the first
   selectable path, uses the best available path on timeout, and the cold-start
   budget is 8 s.
3. Traffic polling gated on the derived UI readiness flag and zeroed counters
   on any IPC error/no-reply, which displayed 0 B/s while NE had routes. It now
   polls whenever NE status is `.connected`/`.reasserting`, keeps the last
   valid counters on transient IPC failure, and logs the failed stage.
4. A failed-start cleanup error replaced the original startup error, hiding the
   real DNS/configuration cause. The original error is now preserved.
5. Control Center reload used the upstream `dev.tfox.flutter-vless.control`
   kind while the app registers `com.tikflow.app.control`. The kind is now read
   from `FlutterVlessControlKindIdentifier` in Info.plist.
6. Two stale `../../ios/...` paths in `Runner.xcodeproj` were corrected to
   `../../../ios/...`.
7. The app no longer requires the native routing bridge unconditionally. It
   probes `getCoreCapabilities()` and only sends `VpnRoutingOptions` when the
   loaded Core reports `vpnRouting`, avoiding a capability-only start failure
   while keeping native routing on the shipped patched runtime.

### Structured diagnostics

`VpnDiagnostics` (bounded ring, 200 events) and `VpnFailure` carry stage, status,
error code, native domain/code and a sanitized reason through the app, engine
and UI. The Home screen shows the failing stage/code and a "Xem nhật ký chẩn
đoán" sheet. No token, password, UUID, URL or raw config is logged.

### Verification status

Added `test/vpn_failure_test.dart`, `test/vpn_diagnostics_test.dart` and
`test/vless_engine_test.dart` (fake platform: no native session is claimed).
CI analyze/test/archive results are reported in the final delivery note.
Real-device connect/disconnect/reconnect and unexpected-termination checks
still require a signed iPhone with a profile granting NE, App Group and
Keychain entitlements; they are not claimed in this workspace.
