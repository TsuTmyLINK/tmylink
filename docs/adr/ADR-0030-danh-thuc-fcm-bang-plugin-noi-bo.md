# ADR-0030 - Đánh thức qua FCM bằng plugin nội bộ, có ở cả hai kênh Android

- **Trạng thái**: Chấp nhận 29/12/2026 (agent chọn theo ủy quyền; quyết định dùng FCM là của ADR-0022 mục 2.6 và chủ dự án 27/12/2026).
- **Bổ sung**: ADR-0022 mục 2.6, 2.10; ADR-0012 mục 2.4 (câu "bản GitHub không có mã đóng của Google" không còn đúng).
- **Liên quan**: `docs/api/dong-bo.md` mục 5a, `docs/THREAT_MODEL.md` T58, plugin `apps/tmylink/wake`.

## 1. Bối cảnh

Chế độ Đơn vị cần báo nhắc việc, đôn đốc khi app Android đang đóng. Lượt nền WorkManager 15 phút có thể bị hệ điều hành hoãn hàng giờ. ADR-0022 đã chọn FCM, chỉ mang mã đánh thức.

## 2. Quyết định

1. **Không dùng `firebase_core`/`firebase_messaging` của Flutter**. `firebase_core` 5.3.0 khai plugin cho Windows, phần dựng của nó tải Firebase C++ SDK vào bản Windows dù app không dùng.
   Thay bằng plugin nội bộ `tmylink_wake`, chỉ Android, chỉ phụ thuộc `com.google.firebase:firebase-messaging`. Không Analytics, Crashlytics, BoM.
2. **Có ở cả kênh `github` và `play`**: người dùng của đơn vị cài từ cả hai nơi và cần nhận nhắc như nhau.
3. **Chỉ hỏi Google khi đã kích hoạt đơn vị**: tắt tự lấy mã, tắt thống kê gửi tin. Chế độ Trên máy không đăng ký gì với Google. Rời đơn vị hoặc bị thu hồi thì xoá mã.
4. **Cấu hình tới từ `--dart-define=TMY_FCM`** (biến `TMY_FCM` của repo), không có `google-services.json` trong repo. Bốn giá trị này nằm trong mọi APK nên không phải bí mật; khoá API giới hạn theo gói +
   chứng thư app và chỉ các API mà FCM cần. Thiếu cờ thì tính năng tắt; workflow phát hành thiếu biến thì dừng.
5. **Tin đến**: dịch vụ chỉ nhận tin đúng một trường `t`, chạy một lượt đồng bộ ngắn rồi thoát, không dịch vụ tiền cảnh. Máy đang khoá không ký được thì hiện "Có nhắc việc mới", không số đếm.

## 3. Phương án bị loại

| Phương án | Vì sao loại |
| --- | --- |
| `firebase_messaging` của Flutter | Kéo SDK vào bản Windows; thêm hai gói và mã không dùng |
| Chỉ có FCM ở kênh `play` | Người cài từ website nhận nhắc trễ mà không biết vì sao |
| UnifiedPush, dịch vụ tiền cảnh giữ WebSocket | Cần app thứ hai hoặc máy chủ đẩy riêng; thông báo thường trực và hao pin |
| Chỉ WorkManager 15 phút | Hệ điều hành hoãn khi máy nghỉ; đôn đốc tới trễ. Vẫn giữ làm đường dự phòng |

## 4. Hệ quả

- Google biết máy nào được đánh thức và lúc nào; đã ghi ở T58, phải nêu ở trang quyền riêng tư trước khi phát hành.
- Máy không có dịch vụ Google Play vẫn dùng lượt nền 15 phút.
- Nâng phiên bản `firebase-messaging` thì kiểm lại quyền gộp trong manifest (`scripts/kiem-goi-android.sh`, chạy ở `flutter.yml` và `release.yml`: quyền ngoài danh sách cho phép ⇒ đỏ).
