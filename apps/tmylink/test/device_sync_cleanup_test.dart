// Bản cũ có đồng bộ thiết bị TsuLink; bản này đã gỡ (TT7 mốc B) và phải dọn khoá riêng + danh sách thiết bị còn lại trên máy.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tmylink/src/services/device_sync_cleanup.dart';
import 'package:tmylink/src/services/key_storage.dart';

final class _FlakyStorage implements KeyStorage {
  _FlakyStorage(this.inner, this.failing);
  final MemoryKeyStorage inner;
  String? failing;

  @override
  Future<String?> read(String key) => inner.read(key);
  @override
  Future<void> write(String key, String value) => inner.write(key, value);
  @override
  Future<void> delete(String key) async {
    if (key == failing) throw StateError('kho bí mật bận');
    await inner.delete(key);
  }
}

void main() {
  late Directory tmp;
  late Directory link;
  late MemoryKeyStorage storage;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('tmylink_don_');
    link = Directory('${tmp.path}/tsulink')..createSync();
    File('${link.path}/vault.json').writeAsStringSync('gia');
    File('${tmp.path}/tmylink.db').writeAsStringSync('kho');
    storage = MemoryKeyStorage()
      ..values.addAll({
        // Viết thẳng tên khoá của bản 26.12.2301: đổi hằng trong mã mà lệch thì test đỏ.
        'tmylink.link_cert.v1': 'gia',
        'tmylink.link_key.v1': 'gia',
        'tmylink.link_storage_key.v1': 'gia',
        SecretKeys.dbKey: 'khoa-kho',
        SecretKeys.pinVerifier: 'pin',
      });
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('xoá thư mục và khoá đồng bộ cũ, giữ kho dữ liệu, khoá kho và PIN', () async {
    await removeDeviceSyncData(storage, link);
    expect(link.existsSync(), isFalse);
    expect(File('${tmp.path}/tmylink.db').existsSync(), isTrue);
    expect(storage.values, {SecretKeys.dbKey: 'khoa-kho', SecretKeys.pinVerifier: 'pin'});
    // Máy sạch: chạy lại không lỗi.
    await removeDeviceSyncData(storage, link);
  });

  test('một phần lỗi không cản phần còn lại; lần sau dọn nốt', () async {
    final flaky = _FlakyStorage(storage, 'tmylink.link_cert.v1');
    await removeDeviceSyncData(flaky, link);
    expect(link.existsSync(), isFalse);
    expect(storage.values.keys, unorderedEquals(['tmylink.link_cert.v1', SecretKeys.dbKey, SecretKeys.pinVerifier]));
    flaky.failing = null;
    await removeDeviceSyncData(flaky, link);
    expect(storage.values.keys, unorderedEquals([SecretKeys.dbKey, SecretKeys.pinVerifier]));
  });
}
