# Rà độc lập chế độ Đơn vị trước phát hành (TT8, 30/12/2026)

> Phạm vi: bảng W1-W8 của ADR-0022, app (Windows, Android), API, trang quản trị, chuỗi phát hành. Người rà không phải người viết mã, chỉ đọc.
> Mã được rà: `e5335a4`; bản sửa ở PR #246 được rà lại lần nữa (mục 4). Nghiệm thu staging cùng ngày: 59/59.

## 1. Kết quả theo W1-W8

| Mục | Kết quả | Ghi chú |
| --- | --- | --- |
| W1-W4 | Đạt | W2 có một rủi ro đã chấp nhận: khoá phần cứng là lời khai của thiết bị |
| W5 | Đạt theo mã | Diễn tập khôi phục trên hạ tầng production còn chờ (`docs/runbooks/DIEN-TAP-DON-VI.md`) |
| W6, W7 | Đạt | |
| W8 | Đạt | |
| Ngoài W1-W8: FCM, chuỗi phát hành | Đạt sau khi sửa V1, V2, V3 | FCM mới kiểm bằng đọc mã |

## 2. Phát hiện và cách xử lý

Không có phát hiện mức cao.

| Mã | Mức | Nội dung | Xử lý |
| --- | --- | --- | --- |
| V1 | Vừa | SDK FCM tự hiện tin có phần `notification` khi app ở nền: ai có quyền gửi thì hiện được chữ giả danh app | `WakeService` gỡ phần đó trước khi SDK đọc (T58) |
| V2 | Vừa | Thẻ phát hành có thể trỏ commit chưa từng vào `main` | `release.yml` kiểm commit phải nằm trên `main` |
| T1 | Thấp | Gói Windows chưa ký được tải lên ở mọi lượt CI | Chỉ tải lên khi bấm chạy tay |
| T2 | Thấp | Cổng điều kiện nhận bằng chứng là chữ bất kỳ | Phải là tệp `.md` có thật, không rỗng, trong `docs/` |
| T3 | Thấp | Cổng gói Android chưa kiểm cấu hình FCM | Kiểm `exported` và các cờ (bốn, tính cả V3) ở cả APK, AAB |
| M1 | Thấp | Trần theo IP tính từng địa chỉ IPv6 | Gộp theo dải /64 |
| M2 | Thấp | `quyen.json` khai một lệnh chưa từng có | Đã gỡ |
| M3 | Thấp | Xem `THREAT_MODEL.md` T59 | Chấp nhận, có lý do |
| M4 | Thấp | CI chạy script cài đặt của gói npm | `npm ci --ignore-scripts` ở mọi workflow |
| M5 | Thấp | Nhật ký lỗi ghi kiểm toán thiếu tên hành động | Đã thêm |

## 2a. Thử xâm nhập ma trận quyền

`server/test/xam-nhap.test.ts`, 30/12/2026: hạt 1000-1029, mỗi hạt 400 bước (12 000 bước), 30/30 đạt: không lộ, không thiếu, không áp lệnh trái quyền.
Chạy lại: `XAM_NHAP=1000:5:400 npx vitest run test/xam-nhap.test.ts` trong `server/`, đổi hạt đầu theo bước 5. Bài chỉ phủ văn bản và đôn đốc qua HTTP.

## 3. Chưa kiểm được bằng đọc mã

- FCM thật, quét QR, cài đè và nâng cấp từ `26.12.2301`: Phase PH1 mục 3 và 7.
- Diễn tập mất máy chủ trên hạ tầng production (W5): phải xong trước khi đưa dữ liệu thật lên.
- Chưa đọc: giới hạn giải nén trong crate `tsubak`; chi tiết `prepare_changes`, `check_audit` ở `tmylink-core`; phần hiển thị cuối `unit_systems.dart`;
  giá trị `hanh_dong` ở từng lời gọi `ghiLog` của trang quản trị.

## 4. Rà lại bản sửa

Lượt rà độc lập thứ hai (30/12) đọc bản sửa và phần lớn các tệp lượt đầu chưa đọc hết (phần còn lại ở mục 3). Không có mức cao; phần mã đọc thêm không có mức vừa.

| Mã | Mức | Nội dung | Xử lý |
| --- | --- | --- | --- |
| V3 | Vừa | Mặc định SDK FCM uỷ quyền cho Google Play services hiện thông báo thay app, không qua `WakeService`, nên bản sửa V1 chưa đủ | Manifest đặt `firebase_messaging_notification_delegation_enabled=false`, cổng gói Android kiểm khoá này. Chưa bản phát hành nào có FCM nên không máy nào giữ uỷ quyền cũ |
| T4 | Thấp | Thẻ phát hành chạy workflow của chính commit nó trỏ tới, nên bước kiểm V2 gỡ được ở commit đó | Rào chính là ruleset chỉ admin tạo thẻ `v*` và Environment `release` chỉ `nguyentrangtinhsu` duyệt được (đo cấu hình GitHub 30/12, xem ghi chú ở ADR-0013) |
| T5 | Thấp | Cổng điều kiện thiếu mục máy chủ production | Thêm `may_chu_production`, đang chưa đạt |
| T6 | Thấp | Bộ lọc liên kết có bí mật chưa bắt `sid`, `code`, `phien`, `accesskey` | Chấp nhận: `sid`, `code` là mã chuyên mục, mã văn bản hợp lệ ở nhiều trang, chặn sẽ sai nhiều; `accesskey` thường là mã định danh có chữ ký đi kèm (đã bị bắt). Rủi ro còn lại: nơi dùng riêng `accesskey` hoặc `phien` làm khoá |

**Kết luận**: không còn phát hiện mức cao; các phát hiện mức vừa (V1-V3) đã sửa trong mã. Hành vi FCM trên máy thật còn phải thử (mục 3).
