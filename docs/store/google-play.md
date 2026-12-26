# Hồ sơ Google Play Console - Tmy LINK

> Nguồn sự thật cho mọi trường trên Play Console (`STORE_SUBMISSION.md` mục 2 + 4.1.1 bộ quy ước, phiếu DP-0010). Lập 06/12/2026 khi
> app CHƯA có trên Play (lần nộp đầu, Phase P9 + Phase `⏰ Play Console` trong `docs/PLAN.md`). **KHÔNG gửi/sửa gì trên Play Console
> trước 26/12/2026.** Ngày gửi: đối chiếu lại từng dòng với manifest gộp của ĐÚNG bản gửi + trang trợ giúp Google (đọc lại trong phiên
> đó, sửa cột ngày), rồi mới điền. Giá trị định danh lấy từ `docs/store/IDENTITY.md`.

## 1. Hành vi thật của bản sẽ gửi (đối chiếu 06/12/2026, chế độ Đơn vị bổ sung 27/12/2026)

- **Hai chế độ**: Trên máy (không tài khoản, dữ liệu chỉ ở máy) và Đơn vị (ADR-0022: tài khoản do quản trị đơn vị cấp, dữ liệu lên máy chủ của hệ). Bản phát hành tới
  `26.12.2301` ẩn hoàn toàn chế độ Đơn vị; tờ khai này viết cho bản có cả hai (bản sẽ gửi Play). Gửi bản chưa có chế độ Đơn vị thì khai lại theo đúng bản đó.
- Không quảng cáo, không phân tích/telemetry, không báo lỗi qua mạng, không SDK bên thứ ba có
  mạng (ADR-0008 bộ quy ước; cổng `check-network-egress.sh`). Dữ liệu nghiệp vụ nằm trong kho SQLCipher trên máy; khoá trong kho bí mật HĐH.
- **Mạng** (`network-egress.json`):
  - (a) E1 - GET bản kê phiên bản đã ký `tsumind.com/.well-known/...` (header `X-Tsu-App` = tên app + phiên bản + kênh + nền tảng, UA
    chung; không định danh người dùng/máy) và tải gói cập nhật từ GitHub Releases (chỉ bản ngoài Play). Bản Play cập nhật qua Play
    In-App Updates `IMMEDIATE` (`android/app/src/play/kotlin/.../UpdateBridge.kt`, thư viện `com.google.android.play:app-update` chỉ ở
    flavor `play` - ADR-0012, P9 M3-M4).
  - Mở địa chỉ hệ thống trong danh bạ: do người dùng bấm, mở bằng trình duyệt của máy (Custom Tabs/trình duyệt ngoài, chỉ `https`) -
    app không gửi gì kèm.
  - (b) E5 - HEAD tới địa chỉ hệ thống do NGƯỜI DÙNG tự nhập/cài từ gói cấu hình đơn vị, chỉ khi người dùng bật giám sát (ADR-0007);
    đi thẳng từ máy tới hệ thống đó, không qua máy chủ TsuMIND.
  - (c) E4 - đồng bộ trực tiếp giữa các thiết bị của chính người dùng trong mạng LAN, mTLS đầu-cuối (TsuLink), khoá chỉ trên các máy đã
    ghép đôi; không máy chủ trung gian.
  - Máy chủ đơn vị `api-tmylink.tsumind.com` (HTTPS và WebSocket), chỉ khi người dùng đã kích hoạt chế độ Đơn vị: gửi nhận dữ liệu công việc theo phân quyền
    (`org_workspace`, ADR-0022). Loại dữ liệu: mục 2a.
- **Quyền trong manifest gộp release** (đối chiếu 06/12 trước khi có flavor; từ P9 dùng `processPlayReleaseMainManifest`, minSdk 26, targetSdk 36): `INTERNET`,
  `ACCESS_NETWORK_STATE`, `CHANGE_WIFI_MULTICAST_STATE` (khám phá máy trong LAN, chỉ khi màn đồng bộ mở), `CAMERA` (quét QR ghép đôi,
  giải mã Rust trên máy, không ML Kit, có hộp giải thích trước và lối nhập địa chỉ thủ công khi từ chối), `POST_NOTIFICATIONS` (nhắc việc,
  tắt mặc định), `RECEIVE_BOOT_COMPLETED` + `WAKE_LOCK` (lập lại lịch nhắc/giám sát), `VIBRATE`, `USE_BIOMETRIC`/`USE_FINGERPRINT` (mở
  khoá app). Đã gỡ: `RECORD_AUDIO`, `WRITE_EXTERNAL_STORAGE`, `READ_EXTERNAL_STORAGE` (quyền suy ra từ camerax - DP-0010),
  `FOREGROUND_SERVICE*`. Nhập/xuất tệp qua bộ chọn tệp hệ thống (SAF).
- **Quyền theo kênh** (ADR-0012 mục 2.1, cập nhật 08/12/2026 - P9 M6). Manifest chính dùng chung cho hai flavor; chỉ khác nhau ở bảng dưới.
  Bản gửi Play là flavor `play` (`--flavor play`), tệp AAB `tsutmylink_<phiên bản>_android-universal.aab`.

  | Mục | `github` (APK trên GitHub Releases) | `play` (AAB gửi Play) | Nguồn |
  | --- | --- | --- | --- |
  | `REQUEST_INSTALL_PACKAGES` | Có - cài bản cập nhật đã kiểm chữ ký bằng `PackageInstaller`, hệ điều hành hỏi cho phép một lần | **Không** (quyền bị Play giới hạn; Play tự cập nhật) | `android/app/src/github/AndroidManifest.xml` |
  | `InstallResultActivity`, `InstallResultReceiver`, `PackageReplacedReceiver` (đều `exported="false"`) | Có | Không | như trên |
  | Thư viện Google Play `app-update` | Không (bản GitHub không có mã đóng của Google) | Có - In-App Updates `IMMEDIATE` | `android/app/build.gradle.kts` `playImplementation` |
  | Mạng tải gói cập nhật | GET `github.com`/`objects.githubusercontent.com`/`release-assets.githubusercontent.com` (gói + mô tả gói ký Ed25519) | Không - Play tải | `network-egress.json` |
  | Mọi quyền còn lại (mục trên) | Như nhau | Như nhau | `android/app/src/main/AndroidManifest.xml` |

  Ngày gửi: chạy `./gradlew :app:processPlayReleaseMainManifest` rồi đối chiếu `build/app/intermediates/merged_manifest/playRelease/`
  (không có `REQUEST_INSTALL_PACKAGES`) - có thì DỪNG, không gửi. Đối chiếu MASVS L2: `docs/security/masvs-l2.md`.
- **Không** Play Integrity / chứng thực gửi máy chủ (ADR-0008 2.2/2.5). Không tính năng AI tạo sinh. Miễn phí, không mua trong app.

## 2. Bảng điền

| Trang / modal | Tên trường (đúng chữ trên trang) | Giá trị | Nguồn (IDENTITY.md / tệp mã / URL) | Giới hạn | Ngày đối chiếu chính sách |
| --- | --- | --- | --- | --- | --- |
| Tạo ứng dụng | App name | `Tmy LINK` | IDENTITY "Tên hiển thị" | 30 | - |
| Tạo ứng dụng | Default language | Tiếng Việt - vi-VN (chỉ tiếng Việt, ADR-0021) | ADR-0021 bộ quy ước | - | - |
| Tạo ứng dụng | App or game / Free or paid | App / Free | IDENTITY "Thanh toán" | - | - |
| Gói | Package name | `com.tsumind.tmylink` (đổi = app mới, KHÔNG BAO GIỜ đổi sau khi tạo) | `android/app/build.gradle.kts` `applicationId` | - | - |
| Store listing | Short description | `Danh bạ, sổ văn bản, nhắc việc cho cán bộ và đơn vị - dữ liệu mã hoá` | IDENTITY "Mô tả ngắn vi" | 80 | - |
| Store listing | Full description | Soạn từ `packaging/package.json` `description.vi` + trang chủ; nêu rõ: chế độ Trên máy không tài khoản, dữ liệu chỉ trên thiết bị; chế độ Đơn vị lưu trên máy chủ | `site/src/components/TrangChu.astro` | 4000 | - |
| Store listing | App icon / Feature graphic / Phone screenshots | Từ `assets/brand/` (BR-0001) + ảnh chụp `website_shots_test` khổ điện thoại | `assets/brand/brand.json` | 512 px / 1024×500 / ≥ 2 ảnh | - |
| Store settings | App category | Productivity (Năng suất) | IDENTITY "Danh mục" | - | - |
| Store settings | Contact details - Website / Email | `https://tmylink.tsumind.com/` / hộp thư hỗ trợ chủ dự án chọn ngày gửi (👤) | IDENTITY "Trang chủ", "Hỗ trợ" | - | - |
| App content | Privacy policy | `https://tmylink.tsumind.com/privacy/` (công khai, không đăng nhập, HTML) | IDENTITY; `site/src/pages/privacy.astro` | - | 06/12/2026 (answer/9859455: bắt buộc kể cả app không thu dữ liệu) |
| App content | App access | Một phần bị giới hạn: chế độ Đơn vị cần mã kích hoạt do đơn vị cấp ⇒ chọn "All or some functionality is restricted", cấp mã của một đơn vị giả cho người duyệt (👤 tạo ngày gửi, mã chỉ sống 24 giờ nên phải hỏi Google cách cấp lại). Phần Trên máy dùng được ngay | hành vi app | - | đọc lại ngày gửi (answer/9859455 "Sign-in details") |
| App content | Ads | No, my app does not contain ads | hành vi app | - | 06/12/2026 (answer/9859455) |
| App content | Content rating (IARC) | Trả lời theo IDENTITY "Xếp hạng nội dung" (dự kiến Mọi lứa tuổi; người dùng cùng đơn vị nhắn đôn đốc cho nhau) | IDENTITY | - | ngày gửi |
| App content | Target audience | 18+ (đề xuất - công cụ cho cán bộ đơn vị), không nhắm trẻ em | hành vi app | - | ngày gửi |
| Data safety | Does your app collect or share any of the required user data types? | **Yes** - thu thập, KHÔNG chia sẻ (ghi chú (a)-(e)) | mục 2a; `network-egress.json` `org_workspace` | - | 27/12/2026 (answer/10787469) |
| Data safety | Is all of the user data collected by your app encrypted in transit? | **Yes** - chỉ HTTPS | `crates/tmylink-sync/src/mang.rs` | - | 27/12/2026 (answer/10787469) |
| Data safety | Do you provide a way for users to request that their data is deleted? | **Yes** - yêu cầu quản trị đơn vị; dữ liệu trên máy xoá bằng rời đơn vị hoặc gỡ app | `site/src/pages/rieng-tu-don-vi.astro` mục "Quyền của bạn" | - | 27/12/2026 (answer/13327111) |
| Data safety | Account deletion URL | App không cho tạo tài khoản và không dẫn tới nơi tạo: tài khoản do quản trị đơn vị cấp. Biểu mẫu vẫn hỏi thì điền `https://tmylink.tsumind.com/rieng-tu-don-vi/#quyen` | ADR-0022; trang quản trị, nút Xoá tài khoản | - | 27/12/2026 (answer/13327111: không nói về tài khoản do tổ chức cấp, **đọc lại ngày gửi**) |
| App content | Government apps | No (app không đại diện/được cơ quan nhà nước phát hành) | IDENTITY "Nhà phát hành" | - | ngày gửi |
| App content | Financial features / Health / News | Không có | hành vi app | - | ngày gửi |
| Release | Countries / regions | Việt Nam | ADR-0021 | - | - |
| Release | App bundle | AAB ký bằng khoá tải lên (Play App Signing); keystore ở GitHub Secrets, không bao giờ ở repo | P9 | - | - |

## 2a. Loại dữ liệu khai "Collected" (27/12/2026, chế độ Đơn vị)

Mọi dòng: **không Shared** (Cloudflare là nhà cung cấp dịch vụ xử lý theo chỉ dẫn, thuộc ngoại lệ "Service providers"; đồng nghiệp trong đơn vị nhận theo phân quyền do người dùng gửi),
**không** xử lý tạm thời (ephemeral), **Optional** (người dùng chọn có kích hoạt chế độ Đơn vị hay không, app vẫn đủ chức năng ở chế độ Trên máy), mục đích **App functionality**.

| Loại trên biểu mẫu | Dữ liệu thật | Mục đích thêm | Nguồn trong mã |
| --- | --- | --- | --- |
| Personal info - Name | Tên người trong trích yếu, ghi chú, danh sách người xử lý khi nhập hoặc đưa sổ lên | - | `crates/tmylink-sync/src/thong_diep.rs` `Lenh.du_lieu` |
| Personal info - User IDs | Mã tài khoản, mã đơn vị đi cùng phiên | Account management | `thong_diep.rs` `Phien`, `KichHoat` |
| Photos and videos - Photos | Ảnh JPG, PNG người dùng tự chọn để đính kèm văn bản | - | `crates/tmylink-attachment/src/`, `tep.rs` `them_tep_gui` |
| Files and docs | Tệp đính kèm người dùng tự chọn (PDF, Word, Excel) và tên tệp | - | `crates/tmylink-sync/src/dong_tep.rs`, `tep.rs` `them_tep_gui` |
| Messages - Other in-app messages | Lời nhắn đôn đốc và phản hồi | - | `thong_diep.rs` `Kieu::DonDoc` |
| App activity - Other user-generated content | Văn bản, việc được giao, tiến độ, ghi chú | - | `thong_diep.rs` `Lenh` |
| App activity - Other actions | Trạng thái hệ thống mình phụ trách, chỉ khi bật công tắc riêng (ADR-0029); nhắc đã tới, đôn đốc đã xem; nhật ký thao tác giữ 12 tháng | Fraud prevention, security, and compliance | `thong_diep.rs` `MucHt`; `docs/DATA_MAP.md` "Nhật ký kiểm toán" |
| Device or other IDs | Mã thiết bị do máy chủ cấp, tên máy, khoá công khai | Fraud prevention, security, and compliance | `thong_diep.rs` `dung_kich_hoat`, `chuoi_ky_phien` |

Không khai: Location, Financial info, Health, Contacts, Web browsing (chỉ mã hệ thống trong danh bạ chung, không địa chỉ, không việc mở hệ thống nào), Crash logs, Diagnostics,
Email, Phone. Địa chỉ IP: máy chủ giữ bản băm khoảng một ngày để chống dò mã, không dùng để định vị; biểu mẫu không có loại riêng cho IP, đọc lại ngày gửi. Mã FCM: app chưa gửi (tính năng chưa bật); bật thì đã nằm trong "Device or other IDs", kiểm lại mục đích.

### Ghi chú Data safety (06/12/2026, sửa 27/12/2026, answer/10787469)

- Định nghĩa: "'Collect' means transmitting data from your app off a user's device"; dữ liệu "only processed locally on the user's
  device and not sent off device does not need to be disclosed"; dữ liệu "unreadable by you or anyone other than the sender and
  recipient as a result of end-to-end encryption does not need to be disclosed".
- (c) Đồng bộ LAN mTLS đầu-cuối giữa máy của chính người dùng ⇒ thuộc ngoại lệ đầu-cuối, không khai.
- (a) GET bản kê: không gửi loại dữ liệu người dùng nào trong danh mục của form (chỉ tên app, phiên bản, kênh, nền tảng - thông tin app, không phải người dùng); máy chủ là trang tĩnh. **Kiểm lại ngày
  gửi**: website chính `tsumind.com` không ghi log định danh theo yêu cầu bản kê (hỏi phiên `tsumind` bằng phiếu nếu chưa có xác nhận) -
  nếu có lưu IP gắn định danh thì khai lại theo form.
- (b) HEAD giám sát: do người dùng bật, tới hệ thống người dùng chỉ định, không tới nhà phát triển hay bên thứ ba của nhà phát triển;
  không mang dữ liệu người dùng (chỉ HEAD tới URL). Trang Google không có câu trực tiếp cho ca này ⇒ **đọc lại phần cuối answer/10787469
  ngày gửi** rồi chốt.
- (d) Chế độ Đơn vị: máy chủ đọc được dữ liệu (không mã hoá đầu cuối giữa người dùng) nên phải khai, xem mục 2a. Trang Google không có hướng dẫn riêng cho app do tổ chức cấp tài khoản.
- (e) Trước ngày gửi, `/privacy/` phải nói đúng cả hai chế độ (hiện viết cho bản chưa có chế độ Đơn vị và trỏ sang `/rieng-tu-don-vi/`): checklist Phase CN6.
- Camera: QR giải mã trên máy, ảnh không lưu, không gửi ⇒ không khai.

## 3. Việc còn lại trước ngày gửi (Phase `⏰ Play Console` trong `docs/PLAN.md`)

- Dựng AAB release thật (flavor `play`), chạy lại `processPlayReleaseMainManifest` ⇒ cập nhật mục 1 nếu quyền đổi.
- Đọc lại 4 trang trợ giúp (10787469, 13327111, 9859455, 9888170) + User Data policy (10144311) trong chính phiên gửi, sửa cột ngày.
- Ghi kết quả vào `logs/store/google-play.md` (STORE_SUBMISSION 4.1.1 bước 6).
