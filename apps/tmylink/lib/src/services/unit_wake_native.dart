import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'unit_background_native.dart';

/// Tổng thời gian một lượt đánh thức: hệ điều hành chỉ cho tin FCM khoảng 20 giây, trừ phần dựng engine
/// và dừng bộ máy. Dài hơn trần 13 giây của nối + kéo (`runUnitTask`) để lượt tự kết thúc êm.
const _budget = Duration(seconds: 15);

/// Điểm vào của lượt đánh thức: `WakeService` (plugin `wake/`) gọi theo TÊN tệp + TÊN hàm này, đổi thì sửa cả hai
/// (`test/unit_wake_test.dart` đối chiếu). Tệp phải được mã app import để có mặt trong bản dựng.
@pragma('vm:entry-point')
Future<void> unitWakeMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await runUnitTask(wake: true).timeout(_budget, onTimeout: stopUnitTask);
  } on Object {
    // Không ghi log; lượt 15 phút kế làm lại.
  } finally {
    // Kênh chỉ báo xong, không mang dữ liệu; WakeService đóng engine.
    await const MethodChannel('com.tsumind.tmylink/wake_run').invokeMethod<void>('done');
  }
}
