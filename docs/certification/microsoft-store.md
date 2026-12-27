# C4 - Microsoft Store (Partner Center) + IARC - Tmy LINK

> `CERTIFICATION.md` C4 mục 2.1 (chỉ đường miễn phí) + `STORE_SUBMISSION.md` mục 4.2. Giá trị lấy từ
> [`docs/store/IDENTITY.md`](../store/IDENTITY.md). Lập 04/12/2026 (P8 M7). Trạng thái: **chưa nộp (chỉ đường miễn phí)**. Đã có
> tài khoản Partner Center cá nhân dùng chung cho cả hệ, 0 đồng (24/12/2026, KN-0074) - KHÔNG mở thêm. Điền như chủ dự án tự điền (`STORE_SUBMISSION.md` 0.1).

## 1. Phí - đối chiếu khi đăng ký

| Ngày đối chiếu | Nguyên văn câu phí trên trang Partner Center | Kết luận |
| --- | --- | --- |
| _(👤/agent điền lúc đăng ký)_ | _(chép nguyên văn)_ | Trang đòi thanh toán (phí đăng ký/năm, thẻ có trừ tiền) ⇒ dừng, ghi `không áp dụng: có phí (đối chiếu <ngày>)` |

Không chọn dịch vụ trả phí của Store (quảng cáo, gói hỗ trợ).

## 2. Gói nộp

- MSIX `tsutmylink_<V>_windows-x64.msix` - artifact `store-msix` (30 ngày) của `release.yml`, dựng kênh `msstore` (Store tự cập nhật,
  app KHÔNG tự tải bản cập nhật - `APP_INTEGRITY.md`). Gói chưa ký; Store ký lại.
- `msix.publisher` (`CN=73A4CFD0-5AA5-4866-B790-5964A41C0691`) và `msix.publisherDisplayName` (`TsuMIND`) đã đúng tài khoản chung.
- **Trước khi nộp**: giữ tên app (hết hiệu lực sau 3 tháng nên chỉ giữ khi sắp nộp), đối chiếu `msix.identityName` trong `packaging/package.json`
  với trang *Product identity* của Partner Center, dựng lại, cập nhật `IDENTITY.md`.
- Phiên bản MSIX: `YY.M.DDNN` bỏ số 0 đầu của DDNN, số thứ tư `0` (26.12.0201 ⇒ `26.12.201.0`) - `package.json` `release.version.rule`.

## 3. Trường hồ sơ

| Trường (Partner Center) | Giá trị |
| --- | --- |
| Tên ứng dụng (đặt trước) | `Tmy LINK` (ADR-0027; giữ chỗ xong thì đối chiếu lại `msix.identityName`) |
| Danh mục | Năng suất (Productivity) |
| Giá | Miễn phí; không mua trong app |
| Thị trường | Mọi thị trường (mặc định) |
| Mô tả ngắn (chỉ tiếng Việt, ADR-0021) | theo `IDENTITY.md` |
| Mô tả | soạn từ trang chủ `tmylink.tsumind.com` (danh bạ, sổ văn bản, nhắc việc, giám sát truy cập, sao lưu `.tsubak`, chế độ Đơn vị); nêu rõ chế độ Đơn vị lưu dữ liệu trên máy chủ; không từ quảng cáo |
| Ảnh chụp màn hình | ≥ 1366×768, 4-6 ảnh từ app Windows thật (P12 hoặc trước khi nộp), tiếng Việt (ADR-0021), dữ liệu giả |
| Biểu tượng | từ `site/scripts/brand-assets.mjs` (logo riêng do chủ dự án giao 05/12/2026, ảnh gốc `assets/brand/source/`, BRAND_ASSETS 15) |
| Chính sách quyền riêng tư | `https://tmylink.tsumind.com/privacy/` |
| Trang hỗ trợ | `https://github.com/TsuTmyLINK/tsutmylink/issues` |
| Yêu cầu hệ thống | Windows 10 2004 (19041) trở lên, x64 (Windows 11 ARM chạy bản x64) |
| Ghi chú cho người chứng nhận (`runFullTrust`) | "Tmy LINK is a Flutter desktop (Win32) app packaged as MSIX; runFullTrust is required for any Win32 desktop app. The app runs as the current user (no elevation), and stores its data encrypted on the device. It connects to the internet to check the signed version manifest, to download the signed system directory, and to run HEAD checks on addresses the user chooses. An optional organisation mode, activated with a one-time code issued by the user's organisation, syncs work items and file attachments with api-tmylink.tsumind.com over HTTPS. All other features work without an account." Kèm mã kích hoạt của một đơn vị giả cho người chứng nhận (👤 tạo ngày nộp, mã chỉ sống 24 giờ) |
| Tính năng AI tạo sinh | Không |

## 4. IARC (bảng câu hỏi xếp hạng tuổi)

Trả lời theo hành vi thật của bản nộp (đối chiếu mã trước khi điền):

| Câu hỏi | Trả lời | Bằng chứng |
| --- | --- | --- |
| Bạo lực, sợ hãi, tình dục, ngôn ngữ thô tục, ma tuý, cờ bạc | Không | app quản lý danh bạ/văn bản |
| Người dùng tương tác/trao đổi nội dung với nhau qua app | **Có**, chỉ ở chế độ Đơn vị: người cùng đơn vị giao việc, ghi chú, gửi lời đôn đốc và tệp cho nhau theo phân quyền; không có người lạ, không nội dung công khai | ADR-0022, ADR-0023; `docs/store/google-play.md` mục 2a |
| Chia sẻ vị trí | Không | không có quyền vị trí |
| Mua bán số (in-app) | Không | - |
| Truy cập Internet không giới hạn | Không - bản kê phiên bản, danh bạ đã ký, giám sát HEAD địa chỉ người dùng chọn, máy chủ đơn vị khi đã kích hoạt; app không có trình duyệt bên trong | `network-egress.json` |

Dự kiến: mọi lứa tuổi (3+), có thể kèm nhãn "người dùng tương tác". 👤 xác nhận câu trả lời trước khi gửi.

## 5. Tờ khai quyền riêng tư

Viết lại 27/12/2026 theo chế độ Đơn vị (ADR-0022, ADR-0044 bộ quy ước). Điền khớp `docs/store/google-play.md` mục 2a (bảng loại dữ liệu) và trang `/privacy`.

- App **có truy cập, thu thập hoặc truyền thông tin cá nhân**: Có. Chỉ khi người dùng kích hoạt chế độ Đơn vị bằng mã do đơn vị cấp, gửi qua HTTPS tới `api-tmylink.tsumind.com`:
  - Do đơn vị hoặc máy chủ cấp: họ tên, chức vụ, mã tài khoản, mã thiết bị.
  - Do người dùng nhập: văn bản, việc được giao, lời đôn đốc, tệp đính kèm.
  - Do app hoặc máy chủ ghi: tên thiết bị, nhật ký thao tác, địa chỉ IP (băm để giới hạn tần suất).
  - Chỉ khi người dùng bật chia sẻ (ADR-0029): trạng thái các hệ thống trong danh bạ chung mà họ đang giám sát.
- Chế độ Trên máy: không tài khoản, dữ liệu chỉ nằm trên thiết bị.
- Không bán, không chia sẻ cho bên thứ ba để quảng cáo; Cloudflare là bên xử lý dữ liệu theo chỉ dẫn. Không telemetry, không quảng cáo.
- Địa chỉ chính sách: `https://tmylink.tsumind.com/privacy/`, phần đơn vị ở `/rieng-tu-don-vi/`. Hai trang phải đã cập nhật **trước** khi nộp.

## 6. Khởi động phiên nộp (khi chủ dự án muốn nộp)

```
👤 Mở phiên nộp duyệt Microsoft Store cho Tmy LINK (khoảng 40 phút): mở phiên Claude mới trong repo tsutmylink, nói
"nộp Store theo docs/certification/microsoft-store.md". Chuẩn bị: đăng nhập sẵn Partner Center trên trình duyệt, điện thoại nhận
mã 2FA. Agent điền mọi trường; bạn đăng nhập, trả lời xác nhận IARC và bấm gửi cuối cùng.
```
