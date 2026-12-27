// Cờ dựng `TMY_UNIT` phải thật sự tới [unitBuildEnv]: thiếu nó thì bản phát hành mất chế độ Đơn vị mà không báo lỗi.
// CI chạy thêm tệp này với `--dart-define=TMY_UNIT=production --dart-define=TMY_EXPECT_UNIT=production`.
import 'package:flutter_test/flutter_test.dart';
import 'package:tmylink/src/services/unit_mode.dart';

void main() {
  test('unitBuildEnv đúng máy chủ truyền lúc dựng, mặc định tắt', () {
    const expected = String.fromEnvironment('TMY_EXPECT_UNIT');
    expect(unitBuildEnv()?.name ?? '', expected);
  });
}
