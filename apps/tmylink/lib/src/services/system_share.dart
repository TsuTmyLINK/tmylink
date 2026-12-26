// Cho lãnh đạo phụ trách xem trạng thái hệ thống của tôi (CN5B, ADR-0029): đồng ý riêng cho từng (tài khoản, máy), gửi gộp khi trạng thái
// đổi hoặc 6 giờ một lần, xoá trên máy chủ khi tắt. Đồng ý và sổ gửi chỉ nằm trong cài đặt của máy, không đi TsuLink, không vào sao lưu.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../bridge/generated/api/unit_sync.dart' show UnitSystemState;
import '../data/directory_repository.dart';
import 'settings_store.dart';
import 'unit_repository.dart';

/// `SystemDto.packId` của mục thuộc danh bạ có chữ ký (`tmylink-core` `directory::SOURCE`). Mục tự thêm và mục của gói cấu hình không bao giờ gửi.
const signedDirectorySource = '@danhba';

/// Trạng thái không đổi thì gửi lại nhiều nhất chừng này một lần.
const systemShareRefresh = Duration(hours: 6);

/// Kết quả kiểm cũ hơn mức này không gửi (máy chủ cũng bỏ).
const systemShareMaxAge = Duration(days: 7);

/// Trạng thái đổi liên tục thì hai lần gửi cách nhau ít nhất chừng này: tối đa 48 lần/ngày, đúng trần một máy của máy chủ.
const systemShareGap = Duration(minutes: 30);

/// Máy chủ báo hết lượt trong ngày thì chờ chừng này (`Retry-After` của máy chủ).
const systemShareFull = Duration(hours: 1);

/// Bấm chọn, bỏ chọn liên tiếp gộp thành một lần gửi.
const systemShareSettle = Duration(seconds: 15);

/// Android: lượt kiểm nền ghi thẳng vào kho mà không báo giao diện ⇒ tự xem lại theo nhịp này.
const systemShareTick = Duration(minutes: 15);

/// Gửi hỏng thì chờ chừng này mới thử lại.
const systemShareRetry = Duration(minutes: 10);

/// Trần số mục của một máy (`dong-bo.md` mục 3d).
const _maxItems = 300;

/// Những gì máy này gửi: hệ thống vừa của tôi, vừa thuộc danh bạ có chữ ký, vừa đang được giám sát và đã có kết quả kiểm. Chỉ mã, trạng thái,
/// giờ kiểm (lõi làm tròn xuống giờ).
List<UnitSystemState> sharedSystems({
  required List<SystemDto> systems,
  required Set<String> mine,
  required List<SystemHealthDto> health,
  required DateTime now,
}) {
  final latest = {for (final h in health) h.systemId: h.latest};
  final from = now.subtract(systemShareMaxAge).millisecondsSinceEpoch;
  final out = [
    for (final s in systems)
      if (s.packId == signedDirectorySource && s.monitor && mine.contains(s.id))
        if (latest[s.id] case final p? when p.checkedMs > from)
          UnitSystemState(systemId: s.id, state: p.state, checkedMs: p.checkedMs),
  ]..sort((a, b) => a.systemId.compareTo(b.systemId));
  return out.length > _maxItems ? out.sublist(0, _maxItems) : out;
}

/// Đã gửi lệnh xoá: máy chủ không giữ gì, chỉ nhớ giờ gửi cuối để giữ khoảng cách.
const _cleared = '-';

/// Lần gửi gần nhất. [sig] rỗng ⇒ đã bắt đầu gửi mà chưa biết kết quả: coi như máy chủ đang giữ dữ liệu.
typedef _Sent = ({String who, String sig, int ms, int newest});

/// Chia sẻ của MỘT (tài khoản, máy). [attach] nghe thay đổi (giao diện); tác vụ nền gọi thẳng [sync] một lần.
class SystemShare extends ChangeNotifier {
  SystemShare({
    required this.repo,
    required this.directory,
    required this.settings,
    required String account,
    required String device,
    required this.canShare,
    required this.canView,
    required this.now,
  }) : _who = '$account|$device';

  final UnitRepository repo;
  final DirectoryRepository directory;
  final SettingsStore settings;

  /// Vai trò được gửi (`bao_trang_thai_he_thong` trong `quyen.json`); `null` ⇒ chưa biết vai trò, chưa làm gì.
  final bool? Function() canShare;

  /// Lãnh đạo: được mở màn trạng thái của người khác.
  final bool Function() canView;
  final DateTime Function() now;
  final String _who;

  bool _disposed = false;
  Listenable? _changes;
  Listenable? _monitor;
  bool _online = false;
  (bool?, bool)? _role;
  Future<void>? _run;
  bool _again = false;
  bool _probing = false;
  Timer? _retry;
  Timer? _next;
  Timer? _settle;
  Timer? _ticker;
  int _fullUntil = 0;

  /// Máy chủ có điểm cuối này không; `null` ⇒ chưa hỏi được.
  bool? get supported => _supported;
  bool? _supported;

  /// Người dùng đã đồng ý trên máy này, với tài khoản này.
  bool get on => settings.systemShareConsent == _who;

  /// Máy chủ đang hoặc có thể còn giữ trạng thái của máy này (dùng cho mọi câu nói dữ liệu có rời máy hay không).
  bool get exposed => sharing || pendingClear;

  /// Đang gửi cho lãnh đạo xem.
  bool get sharing => on && canShare() != false && _supported != false;

  /// Đã tắt mà máy chủ có thể còn giữ bản cũ, đang chờ mạng để xoá.
  bool get pendingClear => !on && _pendingClear;
  bool _pendingClear = false;

  /// Số hệ thống ở lượt tính gần nhất; `null` ⇒ chưa tính.
  int? get count => _count;
  int? _count;

  /// Hiện công tắc: vai trò được gửi và máy chủ có hỗ trợ; đang bật hoặc còn nợ lệnh xoá thì luôn hiện để tắt được.
  bool get visible => on || pendingClear || (canShare() == true && _supported == true);

  /// Nghe [changes] (danh bạ, lượt kiểm), [monitor] (công tắc giám sát), [role] (vai trò) và trạng thái kết nối.
  void attach({required Listenable changes, required Listenable monitor, required Listenable role}) {
    _pendingClear = _holds(settings.systemShareLedger);
    _changes = changes..addListener(_kick);
    // Tắt giám sát thì phần đã gửi phải rời máy chủ ngay, không đợi gộp.
    _monitor = monitor..addListener(sync);
    _roleSource = role..addListener(_onState);
    repo.addListener(_onState);
    _ticker = Timer.periodic(systemShareTick, (_) {
      unawaited(_probe());
      unawaited(sync());
    });
    _onState();
  }

  Listenable? _roleSource;

  void _kick() => _settle ??= Timer(systemShareSettle, () {
    _settle = null;
    unawaited(sync());
  });

  void _onState() {
    if (_disposed) return;
    final online = repo.status.phase == UnitPhase.online;
    final role = (canShare(), canView());
    final connected = online && !_online;
    if (online == _online && role == _role) return;
    _online = online;
    _role = role;
    if (online) {
      // Máy chủ có thể vừa được nâng cấp trong lúc mất kết nối.
      if (connected && _supported == false) _supported = null;
      if (connected) {
        _retry?.cancel();
        _retry = null;
      }
      unawaited(_probe());
      unawaited(sync());
    }
    notifyListeners();
  }

  /// Hỏi một lần xem máy chủ có hỗ trợ không, để biết có hiện công tắc và màn của lãnh đạo.
  Future<void> _probe() async {
    if (_probing || _supported != null || !_online || (canShare() != true && !canView())) return;
    _probing = true;
    try {
      _setSupported(await repo.systemsStatus() != null);
    } on Object {
      // Nhịp sau hoặc lần nối sau hỏi lại.
    } finally {
      _probing = false;
    }
  }

  void _setSupported(bool v) {
    if (_disposed || v == _supported) return;
    _supported = v;
    notifyListeners();
  }

  /// Bật (sau khi người dùng đồng ý) hoặc tắt; tắt thì gửi lệnh xoá ngay, mất mạng thì khi có lại.
  Future<void> setOn(bool value) async {
    await settings.setSystemShareConsent(value ? _who : null);
    _retry?.cancel();
    _retry = null;
    if (!value) _pendingClear = _holds(await settings.readSystemShareLedger());
    if (_disposed) return;
    notifyListeners();
    await sync();
  }

  /// Rời đơn vị: máy chủ giữ thiết bị tới khi quản trị thu hồi nên xoá phần đã gửi trước; không có mạng thì bản cũ tự hết hạn sau 7 ngày.
  Future<void> forget({Duration limit = const Duration(seconds: 5)}) async {
    await setOn(false).timeout(limit, onTimeout: () {});
    await settings.clearSystemShare();
  }

  /// Đưa máy chủ về đúng những gì đang được chia sẻ. Gọi chồng ⇒ chạy thêm đúng một lượt sau lượt đang chạy. Không ném lỗi.
  Future<void> sync() {
    if (_run case final r?) {
      _again = true;
      return r;
    }
    return _run = _syncAll();
  }

  Future<void> _syncAll() async {
    await null;
    try {
      do {
        _again = false;
        if (_disposed || _retry != null || repo.status.phase != UnitPhase.online) break;
        try {
          await _syncOnce();
        } on Object {
          if (_disposed) break;
          // Tắt trong lúc đang gửi mà lượt gửi hỏng ⇒ gửi lệnh xoá ngay, không đợi giãn cách.
          if (_again && !on) continue;
          _retry = Timer(on ? systemShareRetry : const Duration(minutes: 1), () {
            _retry = null;
            unawaited(sync());
          });
          break;
        }
      } while (_again);
    } finally {
      _run = null;
    }
    if (!_disposed) notifyListeners();
  }

  Future<bool> _consented() async => await settings.readSystemShareConsent() == _who;

  Future<void> _syncOnce() async {
    // Đọc thẳng từ kho: tác vụ nền Android và giao diện ở hai isolate.
    final consent = await _consented();
    final sent = _parse(await settings.readSystemShareLedger());
    // Đã tắt thì xoá được ngay cả khi chưa biết vai trò.
    final allowed = consent ? canShare() : false;
    if (allowed == null) return;
    final items = allowed ? await _collect() : const <UnitSystemState>[];
    _count = items.length;
    final held = sent != null && sent.sig != _cleared;
    if (items.isEmpty) {
      if (held) await _clear(sent);
      if (!consent && sent != null) await settings.setSystemShareLedger(null);
      _pendingClear = false;
      return;
    }
    final sig = [for (final s in items) '${s.systemId}:${s.state.name}'].join(',');
    final newest = items.map((s) => s.checkedMs).reduce((a, b) => a > b ? a : b);
    final at = now().millisecondsSinceEpoch;
    // Chưa rõ máy chủ đang giữ gì cũng tính là có mục cần bỏ.
    final ids = {for (final s in items) s.systemId};
    final removed = held && (sent.sig.isEmpty || sent.sig.split(',').any((x) => !ids.contains(x.split(':').first)));
    final age = sent == null || sent.sig.isEmpty || sent.ms > at ? null : at - sent.ms;
    if (age != null && sent!.sig == sig) {
      if (age < systemShareRefresh.inMilliseconds || newest <= sent.newest) return;
    }
    var wait = _fullUntil - at;
    if (age != null && systemShareGap.inMilliseconds - age > wait) wait = systemShareGap.inMilliseconds - age;
    if (wait > 0) {
      // Chưa tới lượt gửi: mục vừa bỏ chọn phải rời máy chủ ngay (lệnh xoá không tính lượt), phần còn lại gửi sau.
      if (removed) await _clear(sent);
      _later(Duration(milliseconds: wait));
      return;
    }
    // Máy chủ cũ: không gửi gì cả.
    if (_supported == null) _setSupported(await repo.systemsStatus() != null);
    if (_supported != true) return;
    // Vừa tắt trong lúc tính ⇒ thôi, lượt kế gửi lệnh xoá nếu cần.
    if (!await _consented()) return;
    await _record((who: _who, sig: '', ms: at, newest: newest));
    try {
      await repo.shareSystemsStatus(items);
    } on ApiError catch (e) {
      if (e.code != 'unit.may_chu' || !e.detail.contains(' 429 ')) rethrow;
      // Hết lượt gửi trong ngày: máy chủ giữ nguyên bản cũ.
      _fullUntil = at + systemShareFull.inMilliseconds;
      if (removed) {
        await _clear(sent);
      } else if (sent == null) {
        await settings.setSystemShareLedger(null);
      } else {
        await _record(sent);
      }
      _later(systemShareFull);
      return;
    }
    await _record((who: _who, sig: sig, ms: at, newest: newest));
    // Tắt trong lúc đang gửi: `setOn` có thể đã đọc sổ trước khi lượt này ghi.
    if (!await _consented()) _again = true;
  }

  Future<void> _clear(_Sent sent) async {
    await repo.shareSystemsStatus(const []);
    await _record((who: _who, sig: _cleared, ms: sent.ms, newest: sent.newest));
  }

  void _later(Duration d) {
    if (_disposed) return;
    _next?.cancel();
    _next = Timer(d, () => unawaited(sync()));
  }

  Future<List<UnitSystemState>> _collect() async {
    if (!await directory.monitorEnabled()) return const [];
    final t = now();
    final bounds = [t.subtract(systemShareMaxAge).millisecondsSinceEpoch, t.millisecondsSinceEpoch];
    return sharedSystems(
      systems: await directory.systems(),
      mine: await directory.mySystems(),
      health: await directory.monitorOverview(bounds),
      now: t,
    );
  }

  Future<void> _record(_Sent s) => settings.setSystemShareLedger(jsonEncode([s.who, s.sig, s.ms, s.newest]));

  /// Theo sổ [raw], máy chủ có thể đang giữ dữ liệu của máy này.
  bool _holds(String? raw) => switch (_parse(raw)) {
    null => false,
    final s => s.sig != _cleared,
  };

  /// `null` khi chưa gửi gì, hoặc sổ là của tài khoản, máy khác (máy chủ đã xoá theo thiết bị cũ).
  _Sent? _parse(String? raw) {
    if (raw == null) return null;
    try {
      if (jsonDecode(raw) case [final String who, final String sig, final int ms, final int newest] when who == _who) {
        return (who: who, sig: sig, ms: ms, newest: newest);
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  /// Ngừng nghe và ngừng gửi. Màn còn giữ đối tượng này vẫn đọc được trạng thái cuối nên không cần `dispose` ngay.
  void close() {
    _disposed = true;
    for (final t in [_retry, _next, _settle, _ticker]) {
      t?.cancel();
    }
    _changes?.removeListener(_kick);
    _monitor?.removeListener(sync);
    _roleSource?.removeListener(_onState);
    repo.removeListener(_onState);
  }
}

/// Chia sẻ của đơn vị đang kích hoạt trên máy này; `null` ⇒ không ở chế độ Đơn vị.
typedef SystemShareSlot = ValueNotifier<SystemShare?>;
