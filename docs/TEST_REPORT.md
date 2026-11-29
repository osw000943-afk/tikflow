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
