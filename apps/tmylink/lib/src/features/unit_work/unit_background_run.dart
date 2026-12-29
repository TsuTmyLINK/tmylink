import 'dart:async';

import '../../../l10n/app_localizations.dart';
import '../../services/reminders.dart';
import '../../services/settings_store.dart';
import '../../services/unit_repository.dart';
import 'unit_alerts.dart';
import 'unit_work_controller.dart';

/// Kết quả một lượt nền.
enum UnitBackgroundResult {
  /// Máy chưa kích hoạt / chưa xác nhận / đã rời ⇒ nơi gọi huỷ lịch.
  inactive,

  /// Giao diện đang giữ bản đệm (nó tự đồng bộ + thông báo) ⇒ bỏ lượt.
  busy,

  /// Đã nối, kéo thay đổi, hiện thông báo, gửi `da_toi`.
  synced,

  /// Không nối được trong hạn (mạng, máy đang khoá màn hình, cần xác thực lại): đã làm mới lịch nhắc cục bộ từ bản đệm.
  offline,

  /// Bị thu hồi: đã xoá dữ liệu đơn vị + lịch nhắc; app báo khi mở.
  revoked,
}

/// Một lượt đồng bộ nền ngắn (Android WorkManager, TT5 B3c): mở bộ máy ⇒ kéo thay đổi ⇒ thông báo CHỈ số đếm ([UnitAlerts], cùng sổ khử
/// trùng lặp với giao diện) ⇒ lõi gửi `da_toi` ⇒ dừng. Không cần mở khoá app: không hiện nội dung nào.
///
/// [repo] phải mở bộ máy ở chế độ nền (`RustUnitEngine.openBackground`). Hàm này dừng và bỏ [repo].
Future<UnitBackgroundResult> runUnitBackground({
  required UnitRepository repo,
  required ReminderNotifier notifier,
  required SettingsStore settings,
  required AppLocalizations localizations,
  required DateTime Function() now,
  bool Function()? stopRequested,

  /// Sau khi kéo xong, còn nối: gửi trạng thái hệ thống nếu người dùng đã bật chia sẻ (ADR-0029).
  Future<void> Function(UnitWorkController c)? share,

  /// Hạn nối được máy chủ.
  Duration connectTimeout = const Duration(seconds: 45),

  /// Lượt do máy chủ đánh thức (FCM): máy khoá hoặc cần xác thực lại ⇒ hiện [unitWakeNoticeId].
  bool wake = false,

  /// Sau khi nối: coi là đã kéo xong khi bản đệm đứng yên chừng này (dài hơn nhịp gửi `da_toi` 3 giây của lõi).
  Duration quiet = const Duration(seconds: 5),

  /// Trần của bước kéo.
  Duration settleTimeout = const Duration(seconds: 40),

  /// Trần chung cho nối + kéo, tính từ đầu lượt. Bỏ trống ⇒ chỉ có hai trần riêng ở trên.
  Duration? overall,
}) async {
  final clock = Stopwatch()..start();
  Duration cap(Duration d) {
    if (overall == null) return d;
    final left = overall - clock.elapsed;
    return left < d ? (left.isNegative ? Duration.zero : left) : d;
  }

  UnitWorkController? controller;
  UnitAlerts? alerts;
  final store = SettingsUnitAlertStore(settings);
  try {
    // Lần dọn trước (thu hồi, rời đơn vị) bị cắt giữa chừng ⇒ dọn nốt, không đợi người dùng mở app.
    await repo.activator.finishInterruptedWipe();
    final profile = await repo.activator.current();
    if (profile == null || !profile.confirmed) return UnitBackgroundResult.inactive;
    repo.beforeRevokedWipe = () async {
      await settings.setUnitRevokedUnread(true, unsent: controller?.snapshot?.unsent ?? 0);
      await settings.setUnitModeOn(false);
    };
    if (stopRequested?.call() ?? false) return UnitBackgroundResult.offline;
    await repo.start();
    if (repo.status.phase == UnitPhase.failed && repo.status.code == 'unit.busy') return UnitBackgroundResult.busy;

    // Đọc bản đệm TRƯỚC khi nối: cần xác thực lại thì bộ máy dừng ngay, vẫn làm mới được lịch nhắc từ ảnh chụp này.
    final c = controller = UnitWorkController(repo: repo, profile: profile);
    await c.settled();

    // Máy đang khoá màn hình ⇒ không ký được, chờ cũng vô ích ⇒ thôi sớm.
    final online = await _until(
      repo,
      cap(connectTimeout),
      (r) => r.status.phase == UnitPhase.online || !r.running || r.lastSignError == 'device_key.locked',
    );
    final connected = online && repo.status.phase == UnitPhase.online;
    final blocked =
        !connected && (repo.lastSignError == 'device_key.locked' || repo.status.phase == UnitPhase.authRequired);
    Future<void> notify() async {
      await c.settled();
      final a = alerts ??= UnitAlerts(
        account: profile.account,
        source: c,
        read: () => c.snapshot,
        notifier: notifier,
        store: store,
        localizations: localizations,
        now: now,
      );
      await a.sync();
    }

    // Lõi gửi `da_toi` ngay khi áp bản ghi, máy chủ thôi đánh thức từ lúc đó. Lượt đánh thức bị hệ điều hành cắt ngắn, nên thông báo
    // theo từng đợt dữ liệu về, không đợi tới lúc bản đệm đứng yên.
    if (connected) await _settle(repo, quiet, cap(settleTimeout), onData: wake ? notify : null);

    // Bộ máy dừng vì giao diện giành bản đệm (`inactive`) hoặc thu hồi ⇒ không thông báo nữa.
    if (repo.running || repo.status.phase == UnitPhase.authRequired) {
      await notify();
      if (connected || (wake && blocked)) await _wakeNotice(notifier, localizations, show: !connected);
    }
    if (connected && share != null && repo.running) {
      await c.settled();
      try {
        await share(c).timeout(const Duration(seconds: 20));
      } on Object {
        // Lượt sau gửi lại.
      }
    }
    // Chờ dừng hẳn; bị thu hồi ⇒ lớp dữ liệu xoá bản đệm, khoá, hồ sơ trong bước này.
    await repo.stop();
    if (repo.status.phase == UnitPhase.revoked) {
      await alerts?.close();
      await clearUnitAlerts(notifier, store);
      return UnitBackgroundResult.revoked;
    }
    return connected ? UnitBackgroundResult.synced : UnitBackgroundResult.offline;
  } finally {
    await alerts?.close();
    controller?.dispose();
    await repo.stop();
    repo.dispose();
  }
}

/// Hiện / gỡ thông báo chung của lượt đánh thức. Đã kéo được dữ liệu ⇒ thông báo có số đếm thay cho nó.
Future<void> _wakeNotice(ReminderNotifier notifier, AppLocalizations l, {required bool show}) async {
  try {
    if (!show) return await clearWakeNotice(notifier);
    if (!notifier.supported || !await notifier.permitted()) return;
    await notifier.show(
      unitWakeNoticeId,
      l.uwWakeTitle,
      l.uwWakeBody,
      payload: unitPayloadHome,
      channel: NoticeChannel.nudges,
    );
  } on Object {
    // Thông báo là phụ.
  }
}

/// Chờ [repo] thoả [test], tối đa [limit]. `false` ⇒ hết hạn.
Future<bool> _until(UnitRepository repo, Duration limit, bool Function(UnitRepository) test) async {
  if (test(repo)) return true;
  final done = Completer<bool>();
  void check() {
    if (!done.isCompleted && test(repo)) done.complete(true);
  }

  final timer = Timer(limit, () {
    if (!done.isCompleted) done.complete(false);
  });
  repo.addListener(check);
  try {
    return await done.future;
  } finally {
    timer.cancel();
    repo.removeListener(check);
  }
}

/// Chờ bản đệm đứng yên [quiet] (máy chủ đẩy phần còn thiếu ngay sau khi nối), tối đa [limit]; dừng sớm khi bộ máy dừng.
/// [onData] chạy ngay khi vừa nối và sau mỗi đợt thay đổi.
Future<void> _settle(UnitRepository repo, Duration quiet, Duration limit, {Future<void> Function()? onData}) async {
  final clock = Stopwatch()..start();
  // Chụp số đợt TRƯỚC khi thông báo: dữ liệu về giữa lúc đang thông báo phải được tính là đợt mới.
  var revision = repo.revision;
  await onData?.call();
  while (repo.running) {
    final left = limit - clock.elapsed;
    if (left <= Duration.zero) return;
    if (!await _until(repo, left < quiet ? left : quiet, (r) => r.revision != revision || !r.running)) return;
    revision = repo.revision;
    if (repo.running) await onData?.call();
  }
}
