import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'settings_store.dart';
import 'unit_mode.dart';
import 'unit_repository.dart';

/// Mã đánh thức FCM của máy này (Android, TT5 mốc C). Tin FCM chỉ chở một chuỗi ngẫu nhiên; nội dung luôn lấy từ máy chủ đơn vị.
abstract interface class WakeSource {
  /// `false` ⇒ bản dựng không có FCM hoặc không phải Android: không gọi gì tới Google.
  bool get supported;

  /// Lấy mã hiện hành; `null` ⇒ máy không có dịch vụ Google Play hoặc chưa lấy được.
  Future<String?> token();

  /// Xoá mã ở Google (cần mạng); ném lỗi khi chưa xoá được.
  Future<void> delete();

  /// Google đổi mã trong lúc app đang chạy.
  Stream<void> get changes;
}

final class NoWakeSource implements WakeSource {
  const NoWakeSource();

  @override
  bool get supported => false;
  @override
  Future<String?> token() async => null;
  @override
  Future<void> delete() async {}
  @override
  Stream<void> get changes => const Stream.empty();
}

/// Kênh của plugin nội bộ `tmylink_wake` (`wake/`).
final class ChannelWakeSource implements WakeSource {
  ChannelWakeSource() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'changed') _changes.add(null);
    });
  }

  static const _channel = MethodChannel('com.tsumind.tmylink/wake');
  final _changes = StreamController<void>.broadcast();

  @override
  bool get supported => true;
  @override
  Future<String?> token() => _channel.invokeMethod<String>('token');
  @override
  Future<void> delete() => _channel.invokeMethod<void>('delete');
  @override
  Stream<void> get changes => _changes.stream;
}

/// Bản dựng có chế độ Đơn vị VÀ có cấu hình FCM (`TMY_FCM`, đọc ở `android/app/build.gradle.kts`).
WakeSource platformWakeSource() =>
    defaultTargetPlatform == TargetPlatform.android &&
        unitBuildEnv() != null &&
        const String.fromEnvironment('TMY_FCM') != ''
    ? ChannelWakeSource()
    : const NoWakeSource();

/// Gửi mã đánh thức lên máy chủ đơn vị: lần nối đầu của mỗi lần mở app, khi Google đổi mã, và mỗi ngày một lần (cả lượt nền).
///
/// Sổ chỉ giữ `<tài khoản>|<máy>|<lúc gửi>`, KHÔNG giữ mã. Sổ được ghi TRƯỚC khi hỏi mã (lúc gửi = 0) để rời đơn vị giữa chừng vẫn biết
/// có mã cần xoá.
final class WakeRegistrar {
  WakeRegistrar({
    required this.repo,
    required this.source,
    required this.settings,
    required this.account,
    required this.device,
    required this.now,
  });

  final UnitRepository repo;
  final WakeSource source;
  final SettingsStore settings;
  final String account;
  final String device;
  final DateTime Function() now;

  static const refresh = Duration(hours: 24);
  static const _tokenTimeout = Duration(seconds: 10);

  StreamSubscription<void>? _sub;
  Future<void> _run = Future.value();
  bool _attached = false;
  bool _closed = false;
  bool _online = false;

  /// Phải gửi kể cả khi sổ còn mới: lần nối đầu sau khi mở app, hoặc Google vừa đổi mã.
  bool _due = true;

  void attach() {
    if (_attached || _closed || !source.supported) return;
    _attached = true;
    repo.addListener(_onRepo);
    _sub = source.changes.listen((_) {
      _due = true;
      if (_online) unawaited(sync());
    });
    _onRepo();
  }

  void _onRepo() {
    final online = repo.status.phase == UnitPhase.online;
    if (online == _online) return;
    _online = online;
    if (online) unawaited(sync(force: _due));
  }

  /// Một lượt; không ném lỗi (đánh thức là phụ, lịch 15 phút vẫn chạy). [force] ⇒ gửi kể cả khi sổ còn mới.
  Future<void> sync({bool force = true}) => _run = _run.then((_) => _sync(force)).catchError((Object _) {});

  Future<void> _sync(bool force) async {
    if (_closed || !source.supported) return;
    final owner = '$account|$device|';
    final ledger = await settings.readUnitWakeLedger();
    final mine = ledger != null && ledger.startsWith(owner);
    if (mine && !force) {
      final sent = int.tryParse(ledger.substring(owner.length)) ?? 0;
      final age = now().millisecondsSinceEpoch - sent;
      if (age >= 0 && age < refresh.inMilliseconds) return;
    }
    // Mã của lần kích hoạt trước chưa kịp xoá ⇒ xoá rồi mới lấy mã mới, không dùng một mã cho hai tài khoản.
    if (ledger != null && !mine) await source.delete().timeout(_tokenTimeout);
    if (_closed) return;
    if (!mine) await settings.setUnitWakeLedger('${owner}0');
    _due = false;
    try {
      final token = await source.token().timeout(_tokenTimeout);
      if (_closed || token == null) return;
      if (!await repo.registerWake(token) || _closed) return;
      await settings.setUnitWakeLedger('$owner${now().millisecondsSinceEpoch}');
    } on Object {
      _due = true; // lần nối kế gửi lại
      rethrow;
    }
  }

  /// Ngừng nghe và chờ lượt đang dở xong - gọi trước [forgetWake].
  Future<void> close() async {
    _closed = true;
    if (_attached) repo.removeListener(_onRepo);
    await _sub?.cancel();
    await _run;
  }
}

/// Rời đơn vị / bị thu hồi: xoá mã ở Google. Chưa từng lấy mã (không có sổ) ⇒ không gọi gì. Xoá hỏng (mất mạng) ⇒ giữ sổ, lần mở app sau
/// thử lại; phía máy chủ, mã đã mất cùng thiết bị.
Future<void> forgetWake(WakeSource source, SettingsStore settings) async {
  if (!source.supported) return;
  try {
    if (await settings.readUnitWakeLedger() == null) return;
    await source.delete().timeout(WakeRegistrar._tokenTimeout);
    await settings.setUnitWakeLedger(null);
  } on Object {
    // Thử lại ở lần sau.
  }
}
