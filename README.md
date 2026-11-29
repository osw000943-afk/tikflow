# TikFlow

TikFlow là một client VPN iOS dùng cho **tài khoản nội bộ**, được xây dựng từ plugin `flutter_vless` (Xray/V2Ray) và kết nối tới backend điều khiển TikTunnel. Mục tiêu của dự án là cung cấp một ứng dụng iOS tối giản: đăng nhập bằng tài khoản nội bộ, đăng ký thiết bị, nhận cấu hình VLESS do backend cấp và thiết lập đường hầm VPN thông qua Network Extension — không có đăng ký công khai, không nhập cấu hình thủ công.

Trạng thái phát hành hiện tại: **v1.0.0+3**, IPA chưa ký (`unsigned`). Xem chi tiết tại phần [Tải xuống](#tải-xuống).

## Tính năng

Tính năng được phân loại theo mức độ kiểm chứng thực tế. Không có tính năng nào dưới đây được coi là đã xác minh trên iPhone thật nếu chưa được nêu rõ.

| Tính năng | Trạng thái kiểm chứng |
|---|---|
| Kết nối VPN (full tunnel) | Đã triển khai trong source: `VlessEngine`, `VpnManager`, `PacketTunnelProvider` (`apps/tikflow/ios/XrayTunnel`). **Chưa chạy trên thiết bị thật** trong môi trường này. |
| Network Extension / Packet Tunnel | Có trong source và có trong IPA (`Payload/Runner.app/PlugIns/XrayTunnel.appex`, bundle id `com.tikflow.app.XrayTunnel`, `com.apple.networkextension.packet-tunnel`). |
| Tích hợp backend | `ApiClient` gọi đầy đủ các endpoint đã ghi nhận: `/api/tikfl/login`, `/api/auth/refresh|me|logout`, `/api/vpn/config|status|metrics`, `/api/friend/live|me`, `/api/net/ping|download|upload`, `/api/friend/devices/register`. Hợp đồng chưa xác thực đã được kiểm tra trực tiếp (`/health`, `/api`, các phản hồi 401). Luồng đã xác thực **chưa kiểm tra** vì không có tài khoản nội bộ. |
| VLESS URI → cấu hình Xray | Chuyển đổi được unit test (`vpn_configuration_service_test.dart`); UUID chỉ lấy từ backend, không sinh tại client. |
| Thống kê kết nối | `TunnelMetricsService` lấy số liệu thật từ backend (`live`, `metrics`, `status`, `ping`) và độ trễ đường hầm; giá trị lỗi được giữ nguyên, **không bịa**. Chưa có ảnh chụp phiên có tài khoản thật để đối chiếu. |
| TLS cho API điều khiển | Client chỉ dùng `https://vn-hn.cldcode.host:23952`; không có HTTP mặc định, không fallback, không cờ build không an toàn, không ngoại lệ ATS trong `Info.plist`. Xác thực chứng chỉ do iOS thực hiện, không tắt validation. **Lưu ý:** chứng chỉ hiện do server cung cấp là tự ký (`CN=localhost`, SAN chỉ localhost/127.0.0.1) nên handshake thất bại; xem chi tiết tại [`docs/TEST_REPORT.md`](docs/TEST_REPORT.md). |
| WebSocket / WSS | Backend `/api` quảng cáo `ws_path: /vpn` và `public_endpoint: wss://vn-hn.cldcode.host:23952`, nhưng thử upgrade TLS tại `/vpn` không trả `101`. TikFlow **chưa bật WSS**; ứng dụng dùng REST qua HTTPS. |
| Quản lý phiên | Token lưu trong iOS Keychain; refresh một lần khi gặp 401; không lưu mật khẩu; từ chối vai trò không phải `friend`. Đã có unit test. |
| App Intents / Controls | `VlessControls.appex` có trong IPA, nhưng extension này yêu cầu iOS 18.0 trong khi ứng dụng khai báo tối thiểu iOS 15.0. |

Những nội dung **không** được quảng cáo là đã hoàn thiện: kết nối VPN trên thiết bị thật, luồng đăng nhập/refresh/logout với tài khoản thật, số liệu metrics có xác thực, TLS/WSS cho kênh điều khiển, và khả năng cài đặt trực tiếp của IPA chưa ký.

## Cài đặt

### Yêu cầu

- iPhone chạy iOS **15.0 trở lên** theo `MinimumOSVersion` trong IPA. Riêng `VlessControls.appex` khai báo iOS **18.0**; trên iOS 15–17 extension này có thể không khả dụng. Con số này mới chỉ được kiểm tra tĩnh từ `Info.plist`, chưa thử trên thiết bị.
- Tài khoản `friend` do backend cấp. Ứng dụng không có đăng ký công khai hay chế độ khách.
- Để cài IPA: một Apple Developer team có quyền **Packet Tunnel Provider**, chứng chỉ và provisioning profile cho `com.tikflow.app`, `com.tikflow.app.XrayTunnel` và `com.tikflow.app.VlessControls`. IPA phát hành **chưa ký**, vì vậy không cài được trên iPhone chưa jailbreak nếu không tự ký lại.

### Cài IPA

1. Tải `TikFlow-unsigned-3.ipa` từ [GitHub Releases](https://github.com/osw000943-afk/tikflow/releases/latest) hoặc dùng bản trong `releases/`.
2. Tự ký lại IPA bằng chứng chỉ của bạn theo hướng dẫn trong [`docs/BUILD_AND_SIGNING.md`](docs/BUILD_AND_SIGNING.md) (ký framework/extension trước, sau đó ký app với entitlements tương ứng), hoặc mở `Payload/Runner.app` trong Xcode và archive/export lại với team của bạn.
3. Cài bản đã ký bằng Xcode, AltStore/Sideloadly hoặc dịch vụ phân phối nội bộ của bạn.
4. Vào **Settings → General → VPN & Device Management**, tin tưởng chứng chỉ/developer profile.
5. Mở TikFlow, đăng nhập bằng tài khoản nội bộ. Khi hệ thống hỏi quyền VPN, chọn **Allow** — địa chỉ VPN chỉ được tạo sau khi người dùng đồng ý.
6. Nhấn Connect. Trạng thái "Connected" chỉ được bắn từ sự kiện packet tunnel của hệ thống, không phải từ lúc nhấn nút.

### Xử lý lỗi cơ bản

- **Không cài được / lỗi "Unverified App"**: IPA chưa ký hoặc profile không khớp bundle id/entitlements. Ký lại với đúng 3 bundle id ở trên.
- **Không thấy quyền VPN**: kiểm tra lại provisioning profile có entitlement `packet-tunnel-provider`, xóa và cài lại ứng dụng để hệ thống hỏi lại quyền.
- **401 / "account_unavailable" / "account_unavailable"**: tài khoản phải có vai trò `friend` và chưa bị khóa/revoke; token hết hạn được refresh một lần tự động.
- **Lỗi "Không thiết lập được kết nối TLS"**: chứng chỉ hiện do server cung cấp không hợp lệ cho `vn-hn.cldcode.host`. Ứng dụng không bỏ qua xác thực; cần server cài chứng chỉ hợp lệ trước khi dùng tài khoản thật. Các lỗi DNS/TCP/401/403/404/500/timeout/JSON sai được hiển thị riêng; dùng nút **Thử lại** để kiểm tra lại.
- **Không có số liệu**: metrics chỉ có khi có phiên `friend` hợp lệ và tunnel đang chạy; ứng dụng giữ giá trị cũ thay vì hiển thị số giả.
- **Extension VPN Controls không xuất hiện**: thiết bị cần iOS 18.0 trở lên.

## Tải xuống

- GitHub Releases: <https://github.com/osw000943-afk/tikflow/releases/latest>
- Phiên bản mới nhất đã kiểm tra: **v1.0.0+3** (build `3`, commit `60fc174`), tạo bởi workflow `ios-release.yml` trên `macos-15`.
- Bản lưu trong repository: `releases/TikFlow-unsigned-3.ipa`.
- Changelog: [CHANGELOG.md](CHANGELOG.md) (lịch sử upstream `flutter_vless`) và `git log` cho các thay đổi riêng của TikFlow. Các bản cũ vẫn giữ nguyên trên GitHub Releases (bản đầu tiên là v1.0.0+1); release mới không ghi đè release cũ.
- SHA-256 của IPA chính thức:

  ```
  22b0e7a0e99a0f5942551df85015cf94ba27ec65c57ecbc58a0c48f1b03e724f  TikFlow-unsigned-3.ipa
  ```

- Kiểm tra: `shasum -a 256 TikFlow-unsigned-3.ipa` (macOS) hoặc `sha256sum TikFlow-unsigned-3.ipa` (Linux).

Cấu trúc IPA đã được kiểm tra: file ZIP không lỗi, chứa `Payload/Runner.app`, bundle id `com.tikflow.app`, version `1.0.0` (build `3`), `MinimumOSVersion 15.0`, kiến trúc `arm64` cho `Runner` và `XrayTunnel`, kèm `XrayTunnel.appex` và `VlessControls.appex`; Info.plist **không còn khóa ATS/ngoại lệ HTTP**. **IPA không có chữ ký và không có provisioning profile**, nên chưa thể cài trực tiếp; phải tự ký lại. GitHub Release chỉ đính kèm IPA; dSYM/xcarchive/checksum được giữ riêng trong artifact của GitHub Actions.

## Build từ source

### Yêu cầu

- macOS với Xcode 16 trở lên, CocoaPods.
- Flutter 3.50.1 / Dart 3.14 theo `FLUTTER_VERSION` trong workflow.
- Apple Developer team và provisioning profile có Packet Tunnel Provider nếu build để cài thiết bị thật.

### Các bước

```bash
cd apps/tikflow
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build ios --config-only --no-codesign \
  --build-name=1.0.0 --build-number=<BUILD_NUMBER>
cd ios
pod install --repo-update
xcodebuild -resolvePackageDependencies \
  -workspace Runner.xcworkspace -scheme Runner \
  -skipPackageUpdates -skipPackagePluginValidation \
  -skipPackageSignatureValidation
```

Đóng gói IPA như workflow (`CODE_SIGNING_ALLOWED=NO`, copy `Runner.app` vào `Payload/`, nén thành `.ipa`). Chi tiết signing và tự ký lại: [`docs/BUILD_AND_SIGNING.md`](docs/BUILD_AND_SIGNING.md).

Cấu hình quan trọng: bundle id `com.tikflow.app` / `com.tikflow.app.XrayTunnel` / `com.tikflow.app.VlessControls`, App Group `group.com.tikflow.app`, entitlements trong `apps/tikflow/ios/**/*.entitlements`. Backend mặc định và bắt buộc là `https://vn-hn.cldcode.host:23952`; `--dart-define=TIKFLOW_API_BASE_URL=...` chỉ được chấp nhận khi dùng `https`. Không đưa chứng chỉ, private key hay khóa API vào repository.

### GitHub Actions

[`.github/workflows/ios-release.yml`](.github/workflows/ios-release.yml) chạy trên `macos-15` khi push vào `main`/`tikflow`, khi mở PR hoặc khi chạy thủ công. Workflow:

1. Cài Flutter, `flutter pub get`, `flutter analyze`, `flutter test`, kiểm tra cấu hình rebrand/entitlements.
2. Tạo cấu hình iOS, resolve SwiftPM, `pod install`.
3. `xcodebuild archive` không ký, đóng gói `TikFlow-unsigned-<build>.ipa`.
4. Kiểm tra IPA (ZIP, Info.plist, bundle id, phiên bản, kiến trúc arm64, trạng thái chữ ký) **trước khi** phát hành.
5. Lưu IPA, xcarchive, dSYM, checksum và release notes vào artifact riêng của Actions để debug (30 ngày).
6. Từ chối phát hành nếu tag `v1.0.0+<build>` đã tồn tại (không ghi đè release cũ), sau đó tạo release mới và **chỉ đính kèm file IPA**.

Kết quả kiểm chứng: run `46229379515` (`2026-11-29`) hoàn thành `success` — `flutter analyze`, `flutter test`, archive, verify IPA, chặn ghi đè release — tạo release `v1.0.0+3` với đúng một asset IPA. Các bản cập nhật tài liệu dùng commit có `[skip ci]` để không tạo vòng lặp build/release.

## Bảo mật

- Không có API key, private key, chứng chỉ, provisioning profile hay credential nào được lưu trong repository. Token được lưu trong iOS Keychain qua `flutter_secure_storage`, không dùng `UserDefaults`; mật khẩu, UUID, access/refresh token không bị ghi log.
- Refresh token dùng một lần theo cơ chế xoay vòng của backend; vai trò không phải `friend` bị từ chối trước khi chạy VPN; readiness và đăng ký thiết bị được kiểm tra trước khi mở tunnel.
- Giới hạn còn tồn tại:
  - Chứng chỉ TLS hiện tại của backend **không hợp lệ** cho `vn-hn.cldcode.host` (tự ký, SAN localhost). Đăng nhập thật sẽ báo lỗi TLS cho tới khi server cài chứng chỉ hợp lệ; client không bỏ qua xác thực để che lỗi này. Không có certificate pinning. Lỗi DNS/TCP/TLS/401/403/404/500/timeout/JSON sai được hiển thị riêng, có nút thử lại kết nối.
  - IPA phát hành **chưa ký**: tự ký bằng chứng chỉ của bạn; không coi bản này là bản cài đặt production.
  - **Chưa kiểm tra trên iPhone thật**: full tunnel, Wi-Fi/cellular, IPv4/IPv6, DNS, reconnect, traffic counter chưa được xác minh bằng thiết bị có tài khoản thật.
  - Backend chỉ xác minh được hợp đồng chưa xác thực; luồng đăng nhập/metrics thật bị chặn do không có tài khoản nội bộ.
  - Không dùng tài khoản thật cho tới khi server có chứng chỉ TLS hợp lệ; báo cáo lỗi bảo mật qua issue riêng thay vì công khai token.

## Attribution & License

TikFlow là sản phẩm dẫn xuất, **không phải sản phẩm chính thức**, không được 13FOX Studio / tfox.dev bảo trợ, tài trợ hay chứng nhận. Dự án kế thừa source, Network Extension, runtime Xray và toàn bộ thông báo bản quyền/giấy phép của upstream **`flutter_vless`** của 13FOX Studio / tfox.dev:

- Upstream: <https://github.com/XIIIFOX/flutter_vless> · <https://pub.dev/packages/flutter_vless>
- Giấy phép: [LICENSE](LICENSE) (MIT). Giữ nguyên [NOTICE](NOTICE), [TRADEMARKS.md](TRADEMARKS.md), [AUTHORS](AUTHORS), [TIKFLOW_NOTICE.md](TIKFLOW_NOTICE.md) và license của từng dependency.
- Xray-core và các thành phần third_party giữ nguyên thông báo bản quyền riêng trong `third_party/` và `doc/release/`.

Mọi redistribution phải giữ nguyên các thông báo bản quyền và giấy phép nêu trên.
