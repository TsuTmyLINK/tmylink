# ADR-0031 - Chuyển Tmy LINK về hệ UBND: phân hệ "Đôn đốc văn bản" và app cài đặt độc lập

- **Trạng thái**: ĐÃ THAY bởi [ADR-0032](ADR-0032-tach-ban-ubnd-thanh-du-an-rieng.md) 31/12/2026. Trước đó: chấp nhận 31/12/2026 (chủ dự án chốt hướng và năm phương án cùng ngày; agent chọn chi tiết theo ủy quyền).
- **Thay thế một phần**: ADR-0022 (máy chủ Cloudflare riêng cho chế độ Đơn vị), ADR-0003 mục 2 (tách riêng khỏi hệ UBND), `docs/PLAN.md` Phase PH1 (phát hành công khai).
- **Liên quan**: `xanuicam/ubnd` (`docs/ARCHITECTURE/KIEN_TRUC_PHAN_QUYEN_BAO_MAT.md`, `docs/DONG_BO_GOOGLE_SHEET.md`), mẫu gộp `dancu`.

## 1. Bối cảnh

Chủ dự án chốt 31/12/2026: dự án chỉ dùng **nội bộ**, đơn giản tối đa; mục đích là theo dõi, kiểm tra, đôn đốc **văn bản gửi các phòng chuyên môn**. Người dùng là chuyên viên
Văn phòng HĐND và UBND và lãnh đạo UBND. Giai đoạn đầu chỉ Phòng Kinh tế và Phòng Văn hóa - Xã hội. Toàn bộ dự án chuyển về hệ UBND, dùng `xanuicam.vn` thay `tsumind.com`, tài khoản
và phân quyền theo `quantri.xanuicam.vn`, giống cách `qlld` và `ubnd-ap-an-hoa` gộp vào `dancu`.

Hệ `xanuicam/ubnd` đã có sẵn: tài khoản, phòng ban, phạm vi T0-T5, bảng `documents`, `tasks`, `task_assignees`, `van_ban_phat_hanh`, nhắc hạn, và đường nhập Google Sheet
(`dongBoSheet`, UPSERT theo `ma_dong_bo`). Tài khoản và phòng ban của hai phòng đã tạo đủ ở đó.

## 2. Quyết định

1. **Làm phân hệ "Đôn đốc văn bản" trong `xanuicam/ubnd`**, giao diện ở `dieuhanh.xanuicam.vn`. Dùng chung backend, cơ sở dữ liệu, tài khoản, phạm vi dữ liệu. Không dựng máy chủ hay đăng nhập thứ hai.
2. **Quyền xem** (theo phạm vi sẵn có của hệ UBND, không tự đặt thêm vai trò):
   - Lãnh đạo xã (T1): thấy, theo dõi, đôn đốc **mọi** đơn vị, phòng, tài khoản trong hệ thống.
   - Lãnh đạo và chuyên viên Văn phòng: văn bản mình phụ trách hoặc theo dõi; xem được bảng tổng hợp chung.
   - Phòng chuyên môn: chỉ văn bản giao cho phòng mình.
3. **Quy trình kết quả hai bước**: phòng chuyên môn tự cập nhật kết quả (số văn bản kết quả, ngày, ghi chú) -> trạng thái "Chờ Văn phòng xác nhận" -> chuyên viên Văn phòng xác nhận mới tính **Hoàn thành**.
   Mỗi lần cập nhật đều có **thông báo kết quả**: thành công thì báo người cập nhật và chuyên viên theo dõi; thất bại (mất quyền, sai dữ liệu, xung đột phiên bản) thì báo ngay người cập nhật kèm lý do.
   Không có thao tác im lặng.
4. **Văn bản của mọi đơn vị đều nhập**, kể cả Trạm Y tế xã, Công an xã và các đơn vị ngoài hai phòng. Hai phòng là phạm vi **hoàn thiện và chạy thử** giai đoạn đầu; đơn vị khác chỉ lãnh đạo và Văn phòng thấy, chưa mở cho chính họ cập nhật.
5. **Ứng dụng Windows/Android Tmy LINK là app cài đặt độc lập**, không phải trang web đóng gói. App là **máy khách của API UBND**: đăng nhập OIDC qua `id.xanuicam.vn`, đọc và ghi cùng dữ liệu với `dieuhanh.`, nhận thay đổi **thời gian thực** nên hai nơi luôn khớp.
   Chế độ Đơn vị của app chuyển sang gọi API UBND; máy chủ Cloudflare riêng (`server/`, `admin/`) dừng sau khi chạy ổn. Chế độ "Trên máy" (danh bạ, giám sát truy cập, sổ cá nhân) giữ nguyên, không cần tài khoản.
6. **Dữ liệu thật** (tệp Excel theo dõi) **không vào repo `tsutmylink`** (Public), AKB, phiếu hay PR. Tệp đã chỉnh lý nằm ở máy chủ dự án; phiên UBND nhập bằng công cụ có chạy thử (mục 4).
7. **Nội bộ, bỏ phần công khai**: không trang Quyền riêng tư, không winget/Scoop/Play, không website `tmylink.tsumind.com`, không hợp đồng xử lý dữ liệu theo mô hình đơn vị ngoài. Việc này thuộc PH1 cũ và chuyển sang trạng thái tạm gác (mục 5).

## 3. Phương án bị loại

| Phương án | Vì sao loại |
| --- | --- |
| Ứng dụng riêng kiểu `dancu` + OIDC | Trùng dữ liệu văn bản và công việc đã có ở `ubnd`; thêm máy chủ và đồng bộ hai chiều |
| Miền con riêng (`dondoc.xanuicam.vn`) | Cán bộ đã dùng `dieuhanh.`; thêm miền là thêm thứ phải nhớ, `ubnd` đang đặt nguyên tắc "không trang mới" |
| Chỉ web, bỏ app | Chủ dự án chốt giữ app Windows/Android độc lập |
| Giữ máy chủ Cloudflare riêng cho app | Hai nguồn dữ liệu, hai bộ tài khoản; trái mục tiêu thống nhất |

## 4. Nhập dữ liệu Excel

- Nguồn: tệp theo dõi đôn đốc tháng 12/2026 (578 văn bản, hai sheet có dữ liệu). Bản chỉnh lý tách số/ngày/cơ quan ban hành, thống nhất tên người và đơn vị, tự tính tình trạng.
  Mọi giá trị đã đổi có nhật ký; 203 chỗ không đủ căn cứ nằm ở danh sách "Cần xác nhận".
- **Chuyên viên Văn phòng xác nhận 203 mục trước khi nhập chính thức** (việc 👤 ở Phase UB1). Chưa xác nhận thì nhập ở trạng thái "Cần xác nhận", không tính vào số liệu quá hạn.
- Nhập **idempotent** theo `ma_dong_bo` (băm từ sheet gốc + số ký hiệu + ngày văn bản; dòng thiếu số dùng sheet + số dòng gốc). Chạy thử trên bản sao trước, đối chiếu số dòng và tổng theo trạng thái, rồi mới nhập thật.
- Ghép người và phòng theo tài khoản đã có ở hệ UBND, không tạo tài khoản mới. Tên không khớp thì dừng và báo, không đoán.

## 5. Hệ quả cho dự án này

- **PH1 và PR #236 (nháp)**: tạm gác, chưa đóng. Khai `release_freeze` tới 30/01/2027 giữ nguyên. Việc 👤 cũ (hợp đồng xử lý dữ liệu, công bố Release, thí điểm O8, trang riêng tư) không làm nữa trừ khi chủ dự án nói lại.
  Quyết định đóng hẳn PR #236 và gỡ khai báo cũ ghi ở Phase UB6, sau khi hệ mới chạy.
- `AGENTS.md` B.5: dòng "không thêm CNAME trỏ `xanuicam.vn`" sửa thành: miền do repo UBND quản lý, repo này không đặt CNAME, không sửa repo UBND; trao đổi bằng phiếu.
- Chuyển quyền sở hữu repo `TsuTmyLINK/tsutmylink` về tổ chức UBND (nếu cần) do chủ dự án làm; agent không tự chuyển. Hỏi lại ở Phase UB6.
- Token OIDC lưu ở kho bảo mật của hệ điều hành (Windows Credential, Android Keystore), không lưu mật khẩu. Cập nhật `docs/THREAT_MODEL.md` cùng PR của Phase UB5.
- Ngân sách: vẫn 0 đồng; dùng hạ tầng UBND đang có.

## 6. Câu hỏi còn mở (phiên UBND trả lời trong phiếu)

1. Cơ chế thời gian thực nào `ubnd` đang dùng (SSE, WebSocket, Upstash pub/sub)? Chưa có thì đề xuất.
2. App máy khách dùng OIDC client nào của `id.xanuicam.vn` (cùng `dancu` XD-0090 hay riêng)?
3. Phân hệ nằm trong bảng `documents`/`tasks` sẵn có hay thêm bảng riêng cho "văn bản giao việc"?
4. Lịch so với RT0-RT2 (runner CI dự phòng) trong `KE_HOACH_VAN_HANH_RIENG_TU.md`.
