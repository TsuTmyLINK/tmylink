// Đánh thức qua FCM (TT5 mốc C), phần Dart: khi nào gửi mã lên máy chủ, sổ không giữ mã, rời đơn vị thì xoá mã; lượt đánh thức khi máy
// khoá chỉ báo chung. Kênh Android có test ở `android/app/src/test`.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tmylink/l10n/app_localizations_vi.dart';
import 'package:tmylink/src/bridge/generated/api/error.dart';
import 'package:tmylink/src/bridge/generated/api/unit_sync.dart';
import 'package:tmylink/src/features/unit_work/unit_alerts.dart';
import 'package:tmylink/src/features/unit_work/unit_background_run.dart';
import 'package:tmylink/src/services/device_key.dart';
import 'package:tmylink/src/services/settings_store.dart';
import 'package:tmylink/src/services/unit_wake.dart';

import 'support.dart';
import 'unit_fakes.dart';

final class FakeWakeSource implements WakeSource {
  String? value = 'ma-gia-1';
  Object? tokenError;
  Object? deleteError;
  int tokens = 0;
  int deletes = 0;
  final controller = StreamController<void>.broadcast(sync: true);

  @override
  bool supported = true;
  @override
  Future<String?> token() async {
    tokens++;
    if (tokenError case final e?) throw e;
    return value;
  }

  @override
  Future<void> delete() async {
    deletes++;
    if (deleteError case final e?) throw e;
  }

  @override
  Stream<void> get changes => controller.stream;
}

Future<void> _tick([int ms = 10]) => Future<void>.delayed(Duration(milliseconds: ms));

/// Lõi xin chữ ký lúc máy khoá màn hình rồi báo mất kết nối.
Future<void> _signLocked(FakeUnitEngine engine) async {
  await engine.sign!(Uint8List(8));
  engine.emit(UnitEventKind.offline, code: 'ky', retryMs: BigInt.from(1000));
}

void main() {
  late FakeWakeSource source;
  late SettingsStore settings;
  late FakePlatform platform;
  late FakeUnitEngine engine;
  late DateTime now;

  WakeRegistrar registrar({String account = 'tk', String device = 'may'}) => WakeRegistrar(
    repo: platform.unitData!,
    source: source,
    settings: settings,
    account: account,
    device: device,
    now: () => now,
  );

  setUp(() async {
    source = FakeWakeSource();
    settings = await freshSettings();
    final u = unitPlatform(role: 'cong_chuc');
    platform = u.platform;
    engine = u.engine;
    now = DateTime.utc(2026, 12, 29, 8);
    await platform.unitData!.start();
    addTearDown(() => platform.unitData!.stop());
  });

  Future<void> online() async {
    engine.emit(UnitEventKind.online);
    await _tick();
  }

  Future<void> offline() async {
    engine.emit(UnitEventKind.connecting);
    await _tick();
  }

  test('mỗi lần mở app gửi một lần khi nối được; nối lại trong ngày không gửi nữa, quá 24 giờ thì gửi lại', () async {
    final w = registrar()..attach();
    await _tick();
    expect((source.tokens, engine.wakes.length), (0, 0), reason: 'chưa nối thì không hỏi Google');
    await online();
    expect(engine.wakes, ['ma-gia-1']);
    final ledger = await settings.readUnitWakeLedger();
    expect(ledger, 'tk|may|${now.millisecondsSinceEpoch}');
    expect(ledger, isNot(contains('ma-gia-1')), reason: 'không giữ mã trên máy');
    await offline();
    await online();
    expect(engine.wakes.length, 1);
    now = now.add(const Duration(hours: 25));
    await offline();
    await online();
    expect(engine.wakes.length, 2);
    await w.close();

    // Mở app lần nữa: sổ còn mới vẫn gửi (mã có thể đã đổi lúc app đóng).
    final again = registrar()..attach();
    await _tick();
    expect(engine.wakes.length, 3);
    await again.close();
  });

  test('Google đổi mã ⇒ gửi ngay khi đang nối, đang mất mạng thì gửi ở lần nối kế', () async {
    final w = registrar()..attach();
    await online();
    source.value = 'ma-gia-2';
    source.controller.add(null);
    await _tick();
    expect(engine.wakes, ['ma-gia-1', 'ma-gia-2']);
    await offline();
    source.value = 'ma-gia-3';
    source.controller.add(null);
    await _tick();
    expect(engine.wakes.length, 2);
    await online();
    expect(engine.wakes.last, 'ma-gia-3');
    await w.close();
  });

  test('lỗi mạng, máy không có dịch vụ Google, máy chủ cũ ⇒ không ném lỗi, sổ không ghi là đã gửi', () async {
    engine.wakeError = const ApiError(code: 'unit.may_chu', detail: '');
    final w = registrar()..attach();
    await online();
    expect(await settings.readUnitWakeLedger(), 'tk|may|0');
    engine.wakeError = null;
    await offline();
    await online();
    expect(engine.wakes, ['ma-gia-1'], reason: 'lần nối kế gửi lại');
    await w.close();

    await settings.setUnitWakeLedger(null);
    engine.wakes.clear();
    engine.wakeSupported = false;
    await registrar().sync();
    expect(await settings.readUnitWakeLedger(), 'tk|may|0');
    source.value = null;
    await registrar().sync();
    expect(engine.wakes.length, 1);
    source.tokenError = StateError('gia');
    await registrar().sync();
  });

  test('lượt nền (force: false): sổ mới thì thôi, sổ của tài khoản khác thì xoá mã cũ rồi đăng ký mới', () async {
    await online();
    await registrar().sync(force: false);
    await registrar().sync(force: false);
    expect((source.tokens, source.deletes), (1, 0));
    // Đồng hồ máy bị chỉnh lùi ⇒ coi như quá hạn, không kẹt.
    now = now.subtract(const Duration(days: 3));
    await registrar().sync(force: false);
    expect(source.tokens, 2);
    await registrar(account: 'khac').sync(force: false);
    expect((source.tokens, source.deletes), (3, 1));
    expect(await settings.readUnitWakeLedger(), startsWith('khac|may|'));
    // Xoá mã cũ chưa được ⇒ chưa đăng ký cho tài khoản mới.
    source.deleteError = StateError('gia');
    await registrar(account: 'ba').sync();
    expect(source.tokens, 3);
    expect(await settings.readUnitWakeLedger(), startsWith('khac|'));
  });

  test('rời đơn vị: chỉ xoá mã khi từng lấy; xoá hỏng thì giữ sổ để thử lại', () async {
    await forgetWake(source, settings);
    expect(source.deletes, 0);
    await online();
    final w = registrar();
    await w.sync();
    await w.close();
    await w.sync();
    expect(source.tokens, 1, reason: 'đã đóng thì không đăng ký lại');
    source.deleteError = StateError('gia');
    await forgetWake(source, settings);
    expect(await settings.readUnitWakeLedger(), isNotNull);
    source.deleteError = null;
    await forgetWake(source, settings);
    expect((source.deletes, await settings.readUnitWakeLedger()), (2, null));
  });

  test('bản dựng không có FCM ⇒ không gọi gì', () async {
    source.supported = false;
    await settings.setUnitWakeLedger('tk|may|0');
    final w = registrar()..attach();
    await online();
    await w.sync();
    await forgetWake(source, settings);
    expect((source.tokens, source.deletes, engine.wakes.length), (0, 0, 0));
    expect(platformWakeSource().supported, isFalse);
  });

  group('lượt đánh thức', () {
    Future<UnitBackgroundResult> run(FakePlatform p, {bool wake = true, int connectMs = 60}) => runUnitBackground(
      repo: p.unitData!,
      notifier: p.notifier,
      settings: settings,
      localizations: AppLocalizationsVi(),
      now: p.now,
      wake: wake,
      connectTimeout: Duration(milliseconds: connectMs),
      quiet: const Duration(milliseconds: 40),
      settleTimeout: const Duration(seconds: 1),
    );

    test('máy khoá ⇒ thông báo chung không số đếm; lượt nối được kế tiếp gỡ nó', () async {
      final u = unitPlatform(role: 'cong_chuc');
      u.platform.notifier.allowed = true;
      u.keys.signError = const DeviceKeyException('device_key.locked');
      final r = run(u.platform, connectMs: 5000);
      await _tick();
      await _signLocked(u.engine);
      expect(await r, UnitBackgroundResult.offline);
      final (title, body, _) = u.platform.notifier.shown[unitWakeNoticeId]!;
      expect('$title $body', isNot(matches(RegExp(r'\d'))));

      final v = unitPlatform(role: 'cong_chuc');
      v.platform.notifier
        ..allowed = true
        ..shown.addAll(u.platform.notifier.shown);
      final again = run(v.platform);
      await _tick();
      v.engine.emit(UnitEventKind.online);
      expect(await again, UnitBackgroundResult.synced);
      expect(v.platform.notifier.shown.keys, isNot(contains(unitWakeNoticeId)));
    });

    test('bộ máy bị dừng trước khi bản đệm đứng yên ⇒ dữ liệu đã về vẫn được thông báo', () async {
      final u = unitPlatform(role: 'cong_chuc');
      u.platform.notifier.allowed = true;
      final repo = u.platform.unitData!;
      final r = runUnitBackground(
        repo: repo,
        notifier: u.platform.notifier,
        settings: settings,
        localizations: AppLocalizationsVi(),
        now: u.platform.now,
        wake: true,
        quiet: const Duration(seconds: 30),
      );
      await _tick();
      u.engine.emit(UnitEventKind.online);
      await _tick();
      seedUnitNudges(u.engine);
      u.engine.emit(UnitEventKind.dataChanged);
      await _tick(100);
      await repo.stop();
      await r;
      expect(u.platform.notifier.shown.keys, contains(unitNudgeNoticeId));
    });

    test('nối + kéo không vượt trần chung dù dữ liệu tới liên tục', () async {
      final u = unitPlatform(role: 'cong_chuc');
      final clock = Stopwatch()..start();
      final r = runUnitBackground(
        repo: u.platform.unitData!,
        notifier: u.platform.notifier,
        settings: settings,
        localizations: AppLocalizationsVi(),
        now: u.platform.now,
        wake: true,
        quiet: const Duration(seconds: 30),
        overall: const Duration(milliseconds: 600),
      );
      await _tick(300);
      u.engine.emit(UnitEventKind.online);
      final feed = Timer.periodic(const Duration(milliseconds: 50), (_) => u.engine.emit(UnitEventKind.dataChanged));
      addTearDown(feed.cancel);
      expect(await r, UnitBackgroundResult.synced);
      expect(clock.elapsed, lessThan(const Duration(seconds: 10)));
    });

    test('nối xong rồi im lặng ⇒ thời gian chờ yên cũng bị trần chung cắt', () async {
      final u = unitPlatform(role: 'cong_chuc');
      final clock = Stopwatch()..start();
      final r = runUnitBackground(
        repo: u.platform.unitData!,
        notifier: u.platform.notifier,
        settings: settings,
        localizations: AppLocalizationsVi(),
        now: u.platform.now,
        wake: true,
        quiet: const Duration(seconds: 30),
        overall: const Duration(milliseconds: 600),
      );
      await _tick();
      u.engine.emit(UnitEventKind.online);
      expect(await r, UnitBackgroundResult.synced);
      expect(clock.elapsed, lessThan(const Duration(seconds: 10)));
    });

    test('lượt 15 phút khi máy khoá, hoặc đánh thức mà chỉ mất mạng ⇒ không báo chung', () async {
      final u = unitPlatform(role: 'cong_chuc');
      u.platform.notifier.allowed = true;
      u.keys.signError = const DeviceKeyException('device_key.locked');
      final r = run(u.platform, wake: false, connectMs: 5000);
      await _tick();
      await _signLocked(u.engine);
      await r;
      expect(u.platform.notifier.shown.keys, isNot(contains(unitWakeNoticeId)));

      final v = unitPlatform(role: 'cong_chuc');
      v.platform.notifier.allowed = true;
      expect(await run(v.platform), UnitBackgroundResult.offline);
      expect(v.platform.notifier.shown.keys, isNot(contains(unitWakeNoticeId)));
    });
  });

  test('tên tệp + tên hàm Kotlin gọi khớp mã Dart; tệp có mặt trong bản dựng', () {
    final kt = File('wake/android/src/main/kotlin/com/tsumind/tmylink/WakeService.kt').readAsStringSync();
    expect(kt, contains('"package:tmylink/src/services/unit_wake_native.dart"'));
    expect(kt, contains('"unitWakeMain"'));
    final dart = File('lib/src/services/unit_wake_native.dart').readAsStringSync();
    expect(dart, contains("@pragma('vm:entry-point')\nFuture<void> unitWakeMain()"));
    expect(
      File('lib/src/bootstrap/platform_native.dart').readAsStringSync(),
      contains("import '../services/unit_wake_native.dart';"),
    );
  });
}
