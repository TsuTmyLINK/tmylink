import 'dart:io';

import 'key_storage.dart';

/// Dọn dữ liệu đồng bộ thiết bị TsuLink của bản cũ (tính năng đã gỡ 27/12/2026, TT7 mốc B): thư mục danh sách thiết bị đã ghép đôi và
/// khoá riêng của thiết bị trong kho bí mật. Không đụng kho dữ liệu của người dùng. Lặp lại được: phần nào lỗi thì bỏ qua, lần mở app
/// sau dọn tiếp. Bỏ hàm này khi không còn bản cũ nào nâng cấp lên.
Future<void> removeDeviceSyncData(KeyStorage storage, Directory dir) async {
  for (final step in <Future<void> Function()>[
    () async {
      if (await dir.exists()) await dir.delete(recursive: true);
    },
    for (final key in SecretKeys.deviceSyncLegacy) () => storage.delete(key),
  ]) {
    try {
      await step();
    } on Object {
      // Tệp đang bị giữ hoặc kho bí mật chưa sẵn sàng: lần mở sau thử lại.
    }
  }
}
