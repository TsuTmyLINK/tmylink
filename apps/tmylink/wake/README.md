# tmylink_wake

Plugin nội bộ (không phát hành), chỉ Android: nhận tin FCM của máy chủ đơn vị và chạy một lượt đồng bộ ngắn (TT5 mốc C, `docs/api/dong-bo.md` mục 5a).

- `WakePlugin`: kênh `com.tsumind.tmylink/wake` (`token`, `delete`, báo `changed`) cho mọi engine. Phần Dart: `lib/src/services/unit_wake.dart`.
- `WakeService`: tin có trường `t` ⇒ dựng engine ngầm, chạy `unitWakeMain` (`lib/src/services/unit_wake_native.dart`), đóng engine khi xong hoặc hết giờ. Tin không chở nội dung nào.
- Cấu hình dự án Firebase tới từ `--dart-define=TMY_FCM` (`android/app/build.gradle.kts`). Thiếu ⇒ không khởi tạo Firebase, không gọi tới Google.
- Tự lấy mã, thống kê gửi tin đều tắt; mã chỉ được hỏi khi máy đã kích hoạt đơn vị.
