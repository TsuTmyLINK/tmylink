import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../../l10n/app_localizations.dart';
import '../bridge/generated/api/directory.dart' show DirectoryHandle, storeExists;
import '../bridge/generated/frb_generated.dart';
import '../data/directory_repository.dart';
import '../features/unit_work/unit_background_run.dart';
import '../features/unit_work/unit_work_controller.dart';
import '../features/unit_work/unit_work_model.dart';
import 'app_lock.dart';
import 'attachment_files.dart';
import 'device_key.dart';
import 'key_storage.dart';
import 'monitor_background_native.dart' show dbPath, monitorCallbackDispatcher;
import 'reminder_notifier_native.dart';
import 'settings_store.dart';
import 'system_share.dart';
import 'unit_background.dart';
import 'unit_mode.dart';
import 'unit_repository.dart';
import 'unit_wake.dart';

const _uniqueName = 'tmylink.unit';

/// Tên tác vụ trong [monitorCallbackDispatcher] (WorkManager chỉ nhận MỘT điểm vào cho cả app).
const unitTaskName = 'unit.sync';

/// Android: 15 phút một lượt (mức nhỏ nhất của WorkManager; hệ điều hành tự hoãn khi Doze), cần mạng, pin không yếu. Không dịch vụ tiền
/// cảnh, không báo thức chính xác. Việc báo tức thì do FCM lo (`unit_wake_native.dart`).
final class WorkManagerUnitBackground implements UnitBackground {
  WorkManagerUnitBackground();

  Future<void>? _init;
  Future<void> _ready() async {
    try {
      await (_init ??= Workmanager().initialize(monitorCallbackDispatcher));
    } on Object {
      _init = null; // lần sau thử lại
      rethrow;
    }
  }

  @override
  Future<void> setEnabled(bool on) async {
    await _ready();
    if (!on) return Workmanager().cancelByUniqueName(_uniqueName);
    await Workmanager().registerPeriodicTask(
      _uniqueName,
      unitTaskName,
      frequency: const Duration(minutes: 15),
      initialDelay: const Duration(minutes: 15),
      constraints: Constraints(networkType: NetworkType.connected, requiresBatteryNotLow: true),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
    );
  }
}

UnitRepository? _current;
Future<void>? _running;
bool _stopRequested = false;

/// Hệ điều hành dừng lượt nền (mất mạng, pin yếu, huỷ lịch): đóng bộ máy và chờ việc đang dở (dọn thu hồi) xong trước khi isolate mất.
Future<void> stopUnitTask() async {
  _stopRequested = true;
  final run = _running;
  if (run == null) return;
  if (_current case final repo?) unawaited(repo.stop());
  await run.timeout(const Duration(seconds: 8), onTimeout: () {});
}

/// Lượt nền (isolate riêng do WorkManager dựng, cùng tiến trình với giao diện nếu app đang mở).
///
/// [wake] ⇒ lượt do máy chủ đánh thức qua FCM: hạn ngắn hơn hẳn, chỉ kéo + thông báo.
Future<void> runUnitTask({bool wake = false}) {
  _stopRequested = false;
  return _running = _runUnitTask(wake);
}

Future<void> _runUnitTask(bool wake) async {
  final env = unitBuildEnv();
  final keys = platformDeviceKeyStore();
  if (env == null || keys == null) return;
  await RustLib.init();
  final storage = SecureKeyStorage();
  final cachePath = unitCachePath(await dbPath());
  final repo = _current = UnitRepository(
    env: env,
    activator: RustUnitActivator(
      env: env,
      keys: keys,
      storage: storage,
      cachePath: cachePath,
      lockEnabled: () => AppLockController.readEnabled(storage),
      background: true,
    ),
    keys: keys,
    storage: storage,
    cachePath: cachePath,
    open: RustUnitEngine.openBackground,
  );
  final settings = SettingsStore(await SharedPreferences.getInstance());
  final wakeSource = platformWakeSource();
  final result = await runUnitBackground(
    repo: repo,
    notifier: LocalReminderNotifier(),
    settings: settings,
    localizations: lookupAppLocalizations(SettingsStore.appLocale),
    now: DateTime.now,
    stopRequested: () => _stopRequested,
    wake: wake,
    share: wake
        ? null
        : (c) async {
            // Hạn riêng trong 20 giây chung: phần này chậm không làm mất phần kia. Lượt đã dừng (có thể vừa bị thu hồi) thì không
            // đăng ký mã nữa.
            try {
              await _shareSystems(repo, settings, storage, c).timeout(const Duration(seconds: 12));
            } on Object {
              // Lượt sau gửi lại.
            }
            if (repo.running) {
              await WakeRegistrar(
                repo: repo,
                source: wakeSource,
                settings: settings,
                account: c.profile.account,
                device: c.profile.device,
                now: DateTime.now,
              ).sync(force: false);
            }
          },
    connectTimeout: Duration(seconds: wake ? 10 : 45),
    // Vẫn dài hơn nhịp gửi `da_toi` 3 giây của lõi. FCM đã nhận tin thì máy chủ không đánh thức lại: lượt hụt chờ lượt 15 phút.
    quiet: Duration(seconds: wake ? 4 : 5),
    settleTimeout: Duration(seconds: wake ? 8 : 40),
    overall: wake ? const Duration(seconds: 13) : null,
  );
  switch (result) {
    case UnitBackgroundResult.inactive || UnitBackgroundResult.revoked:
      // Giao diện có thể vừa kích hoạt xong trong lúc lượt này bị treo ⇒ đọc lại, đừng huỷ lịch vừa đăng ký.
      if ((await repo.activator.current())?.confirmed ?? false) return;
      // Bản tạm đã giải mã của tệp đơn vị không ở lại máy tới lần mở app sau.
      await const SystemAttachmentFiles().purge();
      await forgetWake(wakeSource, settings);
      await Workmanager().cancelByUniqueName(_uniqueName);
    case UnitBackgroundResult.busy:
      // Lõi vừa thúc giao diện nối lại; giữ tiến trình thức một lúc để nó kịp kéo + thông báo (Android đóng băng tiến trình nền ngay
      // khi tác vụ xong).
      await Future<void>.delayed(Duration(seconds: wake ? 10 : 20));
    case UnitBackgroundResult.synced || UnitBackgroundResult.offline:
      break;
  }
}

/// Gửi (hoặc xoá) trạng thái hệ thống theo lựa chọn đã lưu. Chưa từng bật thì không mở kho trên máy.
Future<void> _shareSystems(
  UnitRepository repo,
  SettingsStore settings,
  KeyStorage storage,
  UnitWorkController c,
) async {
  if (settings.systemShareConsent == null && settings.systemShareLedger == null) return;
  final path = await dbPath();
  if (!storeExists(path: path)) return;
  final key = await storage.read(SecretKeys.dbKey);
  if (key == null) return;
  final h = await DirectoryHandle.open(path: path, dbKey: base64Decode(key), create: false);
  final role = c.snapshot?.role;
  final share = SystemShare(
    repo: repo,
    directory: RustDirectoryRepository(h),
    settings: settings,
    account: c.profile.account,
    device: c.profile.device,
    canShare: () => UnitPermissions.canShareSystems(role),
    canView: () => false,
    now: DateTime.now,
  );
  try {
    await share.sync();
  } finally {
    share.close();
    h.dispose();
  }
}

UnitBackground platformUnitBackground() =>
    Platform.isAndroid && unitBuildEnv() != null ? WorkManagerUnitBackground() : const NoUnitBackground();
