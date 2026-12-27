# PHIẾU BÀN GIAO - Phase PH1: phát danh bạ chính thức, Firebase, rồi làm tới khi phát hành

- **Mã phiếu**: BG-0029 (thay BG-0028)
- **Từ**: `agent-tsutmylink` (phiên 27/12) - **Đến**: phiên sau của `agent-tsutmylink`
- **Thời điểm**: 27/12/2026
- **Trạng thái**: MỞ
- **Mô hình**: Opus
- **Kế hoạch**: `docs/PLAN.md` Phase PH1, làm lần lượt mục 1 tới 8

## 1. Chủ dự án đã quyết (27/12)

1. Mọi Phase xong mới phát hành, một lần, có chế độ Đơn vị. Không phát hành bản lẻ.
2. Ủy quyền agent tự làm các bước tiếp theo, gồm tạo dự án Firebase. Agent mở trang trong trình duyệt để chủ dự án đăng nhập, rồi tự làm phần còn lại.
3. Đã đọc danh bạ nháp (10 mục, 5 nhóm) và xác nhận "danh bạ đúng".
4. Đã xác nhận hộp thư quản trị bật xác minh 2 bước, và đã cất khoá giải mã sao lưu vào Bitwarden cá nhân.

Ủy quyền này không gồm: duyệt Environment `production-may-chu` (chủ dự án tự bấm), công bố Release, và khoá ký phát hành app.

## 2. Đã xong

- Nghiệm thu máy chủ chính thức: bước `truoc` và `sau` đều đạt, đăng nhập lại sau 15 phút đạt (#228, #230).
- Danh bạ production: cặp khoá ký, kho R2 `tsutmylink-danhba`, `danhba-tmylink.tsumind.com`, app ghim hai khoá công khai (#231). Lượt deploy Admin 52021471718 đạt. Kho trả 404 vì chưa phát bản nào.
- Sao lưu khoá: `sao-luu-khoa-ky.sh` mã hoá mỗi giờ; `~/.local/bin/chep-khoa-onedrive.sh` chép bản mới nhất và khoá danh bạ dự phòng sang OneDrive lúc 20:30 (timer
  `tsumind-chep-khoa-onedrive`). OneDrive báo đã đồng bộ. Chính sách Windows `DisableFileSyncNGSC` đã gỡ, có chủ dự án đồng ý.

## 3. Việc kế, theo thứ tự

### 3.1. Phát bản danh bạ đầu tiên (PH1 mục 2)

1. Lấy hai phiên Access theo mục 4: phiên thường và phiên `/nhay/`. Phiên nhạy chỉ dùng được 15 phút.
2. `GET /api/danh-ba/xem-truoc`: kiểm vẫn đúng 10 mục, 5 nhóm, chưa có bản đang phục vụ. Nháp đã đổi so với lúc chủ dự án xác nhận (27/12 khoảng 06:10) thì dừng, hỏi lại.
3. `POST /nhay/api/danh-ba/phat-hanh`. Khuôn thân và băm hành động: `admin/web/phat-hanh.ts` hàm `vePhatHanh`, `admin/worker/api.ts` hàm `bamHanhDong`. Lý do ghi thật: chạy bằng công cụ theo ủy quyền.
4. Kiểm: `node scripts/kiem-ban-phat.mjs --env production` (trong `admin/`), rồi kiểm bằng bộ đọc của app.
5. QT4: kèm bản này vào bộ cài (`bundled` ở `crates/tmylink-core/src/directory/feed.rs`). Ghi rủi ro một người phát hành (T38) vào biên bản ra mắt (QT7).

### 3.2. Firebase, chỉ dùng FCM (PH1 mục 3, O7, TT5 mốc C)

1. Đọc trước: ADR-0022 mục 2.6 và 3, `docs/api/dong-bo.md` phần FCM, phiếu `XD-0088.tsutmylink` mục 2.
2. Kiểm dự án đã có sẵn chưa rồi mới tạo. Tắt Google Analytics, không Crashlytics, chỉ gói miễn phí, không gắn thẻ thanh toán. Hỏi chủ dự án dùng tài khoản Google nào.
3. Đăng nhập bằng công cụ dòng lệnh chính thức, để nó mở trang đồng ý trong trình duyệt thường của chủ dự án. Xong việc thì đăng xuất công cụ và xoá phiên trên máy.
4. Tài khoản dịch vụ chỉ có quyền gửi FCM. Khoá của nó vào thẳng secret của Worker qua stdin và kho bí mật; không in, không để tệp khoá trên ổ Windows hay trong repo.
5. Mã: chỉ `server/` gửi FCM, thân chỉ có mã đánh thức; app chỉ thêm `firebase_core`, `firebase_messaging`; khai `push_wake` trong `network-egress.json`; cập nhật tờ khai dữ liệu Play. Rà độc lập bằng opus.

### 3.3. Sau đó

PH1 mục 4 tới 8. Mục 4 (bật chế độ Đơn vị, gỡ TsuLink) không cần chủ dự án, làm được trong lúc chờ Firebase.

## 4. Cách lấy phiên Access cho công cụ

- Google từ chối đăng nhập trong trình duyệt do script mở. Không lách, không lấy cookie từ trình duyệt của chủ dự án.
- Dùng `cloudflared access login`. Công cụ và mẫu: `~/.local/share/tsumind/cong-cu-access/` (`sau.mjs` có đăng xuất Access trước, hàm `dangNhap`, `gui`, `bam`). KHÔNG chạy lại nguyên `sau.mjs`
  hay `cli.mjs`: chúng khôi phục và tạo dữ liệu ở đơn vị thử; chép các hàm dùng chung sang script mới.
- Mở trang bằng `powershell.exe Start-Process`; nói trước với chủ dự án sẽ có mấy thẻ và bấm Approve ở đâu. Không in token. Bị `can-xac-thuc-lai` thì đăng xuất Access rồi lấy phiên mới.
- AKB: `LES-20261227-0408-c0ce`.

## 5. Bẫy

- Thay đổi trong `crates/tmylink-ffi/src/api`, kể cả hàm riêng, phải chạy `scripts/gen-bridge.sh`, nếu không job "Tệp sinh" trượt.
- Test trang quản trị cần thư mục `target` mặc định: đừng đặt `CARGO_TARGET_DIR` khi chạy `npm run build:wasm`.
- Hook chặn lệnh có chữ `secret list` nối với `tail`, và bộ lọc `--jq` có ngoặc vuông. Đổi sang dạng hiển thị mặc định hoặc bỏ phần không cần, không tìm đường vòng.
- Bộ cài OneDrive tạo sẵn thư mục khi chưa đăng nhập; tệp chép vào đó chưa chắc đã lên mây. Kiểm cột "Availability status".

## 6. Chờ

- 👤 Đơn vị thí điểm (O8), hợp đồng và hồ sơ dữ liệu cá nhân (ADR-0044 mục 2.3 của bộ quy ước), duyệt câu chữ (O5).
- 👤 Nên có thêm một cách xác thực thứ hai cho trang quản trị ngoài TOTP (LO-0049).
- Phiên điều phối: luật tần suất cho API, phiếu `XD-0101`. Cần trước khi ra mắt.
- Chưa gửi: phiếu `KN` cho bộ quy ước về cách chép khoá sang OneDrive (script nằm ngoài repo, chỉ có trên máy `dell`).
- Chưa thử khôi phục từ tệp tải lại từ OneDrive.
- "Đơn vị thử nghiệm" còn trên production để thử app; xong thì ngừng theo `API-HA-TANG.md` mục 5a.

## Kết quả

Tới 27/12/2026, chưa đóng:

- Mục 1: không đổi, chờ LO-0049 (👤) và XD-0101.
- Mục 2: CHƯA phát danh bạ. Chờ 👤 bấm Approve hai lần khi ngồi máy.
- Mục 3: chờ 👤 chọn tài khoản Google cho Firebase.
- Mục 4: xong (PR #233, #234, #235).
- Mục 5: website viết xong ở PR nháp #236, chỉ gộp lúc phát hành; hồ sơ Microsoft Store đã viết lại; còn O5 và phần FCM.
- Mục 6-8: chưa làm.
