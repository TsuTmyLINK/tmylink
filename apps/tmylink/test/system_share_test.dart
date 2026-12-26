// Cho lãnh đạo xem trạng thái hệ thống của tôi (CN5B, ADR-0029): gói gửi chỉ có hệ thống trong danh bạ có chữ ký, đồng ý theo (tài khoản, máy),
// nhịp gửi, xoá khi tắt; công tắc, nhãn, câu chữ; màn của lãnh đạo.
import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tmylink/src/app_scope.dart';
import 'package:tmylink/src/bridge/generated/api/unit_sync.dart';
import 'package:tmylink/src/data/directory_repository.dart';
import 'package:tmylink/src/data/memory_directory.dart';
import 'package:tmylink/src/features/shell/home_shell.dart';
import 'package:tmylink/src/services/settings_store.dart';
import 'package:tmylink/src/services/system_share.dart';

import 'support.dart';
import 'unit_fakes.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

typedef _Case = ({
  SystemShare share,
  FakeUnitEngine engine,
  MemoryDirectoryRepository repo,
  SettingsStore settings,
  _Clock clock,
});

final class _Clock {
  DateTime now = fakeNow;
}

Future<_Case> _open({
  bool? role = true,
  SettingsStore? settings,
  String device = 'tb-gia',
  void Function(FakeUnitEngine e)? before,
  bool online = true,
}) async {
  final u = unitPlatform(role: 'cong_chuc');
  before?.call(u.engine);
  final s = settings ?? await freshSettings();
  final repo = shareDirectory();
  final clock = _Clock();
  final data = u.platform.unitData!;
  await data.start();
  if (online) u.engine.emit(UnitEventKind.online);
  await Future<void>.delayed(Duration.zero);
  final share = SystemShare(
    repo: data,
    directory: repo,
    settings: s,
    account: unitAccounts['cong_chuc']!,
    device: device,
    canShare: () => role,
    canView: () => false,
    now: () => clock.now,
  );
  addTearDown(share.close);
  return (share: share, engine: u.engine, repo: repo, settings: s, clock: clock);
}

Future<(FakePlatform, FakeUnitEngine, SettingsStore)> _app(
  WidgetTester t,
  String role, {
  void Function(FakeUnitEngine e)? before,
}) async {
  final u = unitPlatform(role: role, repo: shareDirectory());
  before?.call(u.engine);
  final (_, s) = await pumpApp(t, platform: u.platform, prefs: {'unit.mode_on': true}, size: const Size(1100, 1600));
  u.engine.emit(UnitEventKind.online);
  await t.pumpAndSettle();
  return (u.platform, u.engine, s);
}

void main() {
  group('gói gửi', () {
    test(
      'chỉ hệ thống của tôi + danh bạ có chữ ký + đang giám sát; không liên kết, tên, mục tự thêm, mục gói cấu hình',
      () async {
        final c = await _open();
        await c.share.setOn(true);
        expect(c.engine.shared, hasLength(1));
        expect(
          [for (final s in c.engine.shared.single) (s.systemId, s.state)],
          [(shareSystemA, HealthState.down), (shareSystemB, HealthState.up)],
        );
        final all = c.engine.shared.single.toString();
        for (final cam in ['http', 'example', 'riengtu', 'goi', 'Hệ thống']) {
          expect(all, isNot(contains(cam)), reason: cam);
        }
      },
    );

    test('bỏ chọn hoặc tắt giám sát một hệ thống thì gói kế không còn nó; tắt giám sát chung thì xoá hết', () async {
      final c = await _open();
      await c.share.setOn(true);
      await c.repo.changeMySystems(remove: [shareSystemB]);
      await c.share.sync();
      expect(c.engine.shared.last, isEmpty, reason: 'chưa tới lượt gửi: mục bỏ chọn vẫn phải rời máy chủ ngay');
      await c.repo.changeMySystems(remove: ['khongtheodoi']);
      await c.share.sync();
      expect(c.engine.shared, hasLength(2));
      c.clock.now = fakeNow.add(systemShareGap);
      await c.share.sync();
      expect([for (final s in c.engine.shared.last) s.systemId], [shareSystemA]);
      await c.repo.setMonitorEnabled(false);
      await c.share.sync();
      expect(c.engine.shared.last, isEmpty);
      await c.share.sync();
      expect(c.engine.shared, hasLength(4), reason: 'đã xoá rồi thì không gửi lệnh xoá nữa');
    });

    test('kết quả kiểm quá 7 ngày không gửi', () async {
      final c = await _open();
      c.clock.now = fakeNow.add(const Duration(days: 8));
      await c.share.setOn(true);
      expect(c.engine.shared, isEmpty);
      expect(c.share.count, 0);
    });
  });

  group('nhịp gửi', () {
    test('trạng thái đổi thì gửi ngay; không đổi thì đủ 6 giờ mới gửi lại', () async {
      final c = await _open();
      await c.share.setOn(true);
      c.clock.now = fakeNow.add(const Duration(hours: 5));
      c.repo.health = shareHealth(at: c.clock.now);
      await c.share.sync();
      expect(c.engine.shared, hasLength(1));
      c.clock.now = fakeNow.add(const Duration(hours: 6));
      await c.share.sync();
      expect(c.engine.shared, hasLength(2));
      c.clock.now = fakeNow.add(const Duration(hours: 13));
      await c.share.sync();
      expect(c.engine.shared, hasLength(2), reason: 'không có lượt kiểm mới thì gửi lại không thêm gì');
      c.repo.health = shareHealth(at: c.clock.now, a: HealthState.up);
      await c.share.sync();
      expect(c.engine.shared.last.first.state, HealthState.up);
    });

    test('nhấp nháy cả ngày: không quá 48 lần gửi', () async {
      final c = await _open();
      await c.share.setOn(true);
      for (var i = 1; i < 288; i++) {
        c.clock.now = fakeNow.add(Duration(minutes: 5 * i));
        c.repo.health = shareHealth(at: c.clock.now, a: i.isEven ? HealthState.down : HealthState.slow);
        await c.share.sync();
      }
      expect(c.engine.shared.where((x) => x.isNotEmpty).length, lessThanOrEqualTo(48));
      expect(c.engine.shared.length, greaterThan(20));
    });

    test('máy chủ báo hết lượt (429): mục bỏ chọn vẫn bị xoá ngay, chờ một giờ mới gửi lại', () async {
      final c = await _open();
      await c.share.setOn(true);
      c.engine.shareError = const ApiError(code: 'unit.may_chu', detail: 'máy chủ 429 qua_nhieu');
      c.clock.now = fakeNow.add(const Duration(hours: 1));
      c.repo.health = shareHealth(at: c.clock.now, a: HealthState.slow);
      await c.share.sync();
      expect(c.engine.shared, hasLength(1));
      await c.repo.changeMySystems(remove: [shareSystemB]);
      await c.share.sync();
      expect(c.engine.shared.last, isEmpty);
      c.engine.shareError = null;
      c.clock.now = fakeNow.add(const Duration(minutes: 90));
      await c.share.sync();
      expect(c.engine.shared, hasLength(2));
      c.clock.now = fakeNow.add(const Duration(hours: 2));
      await c.share.sync();
      expect([for (final s in c.engine.shared.last) s.systemId], [shareSystemA]);
    });

    test('gửi hỏng thì lượt sau gửi lại, không ném lỗi', () async {
      final c = await _open(
        before: (e) => e.shareError = const ApiError(code: 'unit.mang', detail: ''),
      );
      await c.share.setOn(true);
      expect(c.engine.shared, isEmpty);
      c.engine.shareError = null;
      await c.share.sync();
      expect(c.engine.shared, isEmpty, reason: 'đang chờ giãn cách');
      await c.share.setOn(true);
      expect(c.engine.shared, hasLength(1));
    });
  });

  group('đồng ý', () {
    test('mặc định tắt: không gửi, không hỏi máy chủ', () async {
      final c = await _open();
      await c.share.sync();
      expect((c.share.on, c.engine.shared.length, c.engine.systemsCalls), (false, 0, 0));
    });

    test('gắn với đúng tài khoản và máy: kích hoạt lại thành máy khác thì phải hỏi lại', () async {
      final c = await _open();
      await c.share.setOn(true);
      final d = await _open(settings: c.settings, device: 'tb-khac');
      await d.share.sync();
      expect((d.share.on, d.engine.shared.length), (false, 0));
    });

    test('tắt thì xoá ngay; mất mạng thì xoá khi có lại, kể cả sau khi mở lại app', () async {
      final c = await _open();
      await c.share.setOn(true);
      await c.share.setOn(false);
      expect(c.engine.shared.last, isEmpty);
      expect(c.share.pendingClear, isFalse);

      await c.share.setOn(true);
      c.engine.emit(UnitEventKind.offline);
      await Future<void>.delayed(Duration.zero);
      final n = c.engine.shared.length;
      await c.share.setOn(false);
      expect((c.engine.shared.length, c.share.pendingClear), (n, true));
      final d = await _open(settings: c.settings);
      await d.share.sync();
      expect(d.engine.shared, [isEmpty]);
      expect(c.settings.systemShareLedger, isNull);
    });

    test('gửi dở mà không biết kết quả rồi tắt ⇒ vẫn gửi lệnh xoá', () async {
      final c = await _open(
        before: (e) => e.shareError = const ApiError(code: 'unit.mang', detail: ''),
      );
      await c.share.setOn(true);
      c.engine.shareError = null;
      await c.share.setOn(false);
      expect(c.engine.shared, [isEmpty]);
    });

    test('tắt đúng lúc đang gửi mà gửi hỏng ⇒ lệnh xoá đi ngay', () async {
      final c = await _open();
      await c.share.setOn(true);
      final gate = Completer<void>();
      c.engine.shareGate = gate;
      c.clock.now = fakeNow.add(const Duration(hours: 1));
      c.repo.health = shareHealth(at: c.clock.now, a: HealthState.slow);
      final run = c.share.sync();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      final off = c.share.setOn(false);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      c.engine.shareGate = null;
      gate.completeError(const ApiError(code: 'unit.mang', detail: ''));
      await run;
      await off;
      expect(c.engine.shared.last, isEmpty);
      expect(c.settings.systemShareLedger, isNull);
    });

    test('đã tắt thì xoá được cả khi chưa biết vai trò', () async {
      final c = await _open();
      await c.share.setOn(true);
      final x = await _open(settings: c.settings, role: null);
      await x.share.setOn(false);
      expect(x.engine.shared, [isEmpty]);
    });

    test('chưa biết vai trò thì chưa làm gì; vai trò không được gửi thì xoá phần đã gửi', () async {
      final c = await _open();
      await c.share.setOn(true);
      final x = await _open(settings: c.settings, role: null);
      await x.share.sync();
      expect(x.engine.shared, isEmpty);
      final d = await _open(settings: c.settings, role: false);
      await d.share.sync();
      expect(d.engine.shared, [isEmpty]);
      expect(d.share.sharing, isFalse);
    });

    test('máy chủ cũ: không gửi gì', () async {
      final c = await _open(before: (e) => e.systemsList = null);
      await c.share.setOn(true);
      expect((c.engine.shared.length, c.share.supported, c.share.sharing), (0, false, false));
      expect(c.settings.systemShareLedger, isNull);
    });

    test('rời đơn vị: xoá phần đã gửi trước, rồi quên lựa chọn', () async {
      final c = await _open();
      await c.share.setOn(true);
      c.share.repo.beforeLeave = c.share.forget;
      await c.share.repo.leave();
      expect(c.engine.shared.last, isEmpty);
      expect((c.settings.systemShareConsent, c.settings.systemShareLedger), (null, null));
    });
  });

  group('giao diện người gửi', () {
    testWidgets('bật qua hộp đồng ý, mọi câu nói về dữ liệu đổi theo, tắt thì trở lại', (t) async {
      final (p, engine, _) = await _app(t, 'cong_chuc');
      await _tap(t, find.byIcon(Icons.settings_outlined).first);
      expect(find.textContaining('Kết quả chỉ lưu trên máy này'), findsOneWidget);
      await _tap(t, _key('share-systems'));
      for (final s in ['Ai xem được', 'Gửi gì', 'Không gửi', 'Dừng lúc nào cũng được']) {
        expect(find.text(s), findsOneWidget);
      }
      await _tap(t, find.text('Huỷ'));
      expect(engine.shared, isEmpty, reason: 'không đồng ý thì không gửi');
      await _tap(t, _key('share-systems'));
      await _tap(t, _key('share-confirm'));
      expect(engine.shared, hasLength(1));
      expect(find.textContaining('chỉ lưu trên máy này'), findsNothing);
      await _tap(t, _key('settings-mine'));
      expect(find.textContaining('không gửi lên máy chủ'), findsNothing);
      expect(find.textContaining('Lãnh đạo phụ trách xem được trạng thái'), findsOneWidget);
      await _tap(t, find.byType(BackButton));

      await _tap(t, find.byIcon(Icons.apps_outlined).first);
      expect(find.text('Lãnh đạo phụ trách xem được'), findsOneWidget);
      expect(find.textContaining('chỉ lưu trên máy này'), findsNothing);

      // Lượt kiểm mới có kết quả khác ⇒ tự gửi.
      p.repo.health = shareHealth(at: fakeNow, a: HealthState.slow);
      p.clock = unitFakeNow.add(const Duration(minutes: 31));
      AppScope.of(t.element(find.byType(HomeShell))).changes.bump();
      await t.pump(systemShareSettle);
      await t.pumpAndSettle();
      expect(engine.shared.last.first.state, HealthState.slow);

      // Android: lượt kiểm nền ghi thẳng vào kho, không báo giao diện ⇒ nhịp tự xem lại vẫn gửi.
      p.clock = unitFakeNow.add(const Duration(minutes: 62));
      p.repo.health = shareHealth(at: p.clock);
      await t.pump(systemShareTick);
      await t.pumpAndSettle();
      expect(engine.shared.last.first.state, HealthState.down);

      // Tổng quan (Trên máy) cũng không được nói sai.
      await _tap(t, _key('unit-mode-switch'));
      await _tap(t, _key('unit-mode-local'));
      await openDashboard(t);
      expect(find.textContaining('không gửi đi đâu'), findsNothing);
      expect(find.textContaining('để lãnh đạo phụ trách xem'), findsOneWidget);

      await _tap(t, _key('unit-mode-switch'));
      await _tap(t, _key('unit-mode-unit'));

      await _tap(t, find.byIcon(Icons.settings_outlined).first);
      await _tap(t, _key('share-systems'));
      expect(engine.shared.last, isEmpty);
      await _tap(t, find.byIcon(Icons.apps_outlined).first);
      expect(find.text('Lãnh đạo phụ trách xem được'), findsNothing);
      expect(find.textContaining('chỉ lưu trên máy này'), findsOneWidget);
    });

    testWidgets('chỉ bật giám sát và chọn của tôi mà không bật công tắc ⇒ không gói nào rời máy', (t) async {
      final (p, engine, _) = await _app(t, 'van_thu');
      p.repo.health = shareHealth(at: fakeNow, a: HealthState.slow);
      AppScope.of(t.element(find.byType(HomeShell))).changes.bump();
      await t.pump(systemShareTick);
      await t.pumpAndSettle();
      expect(engine.shared, isEmpty);
    });

    for (final (role, seen) in const [
      ('truong_bo_phan', true),
      ('van_thu', true),
      ('cong_chuc', true),
      ('lanh_dao', false),
      ('quan_tri', false),
    ]) {
      testWidgets('công tắc theo vai trò $role: ${seen ? 'có' : 'không'}', (t) async {
        await _app(t, role);
        await _tap(t, find.byIcon(Icons.settings_outlined).first);
        expect(_key('share-systems'), seen ? findsOneWidget : findsNothing);
      });
    }

    testWidgets('máy chủ cũ hoặc máy không ở chế độ Đơn vị: không có công tắc', (t) async {
      await _app(t, 'cong_chuc', before: (e) => e.systemsList = null);
      await _tap(t, find.byIcon(Icons.settings_outlined).first);
      expect(_key('share-systems'), findsNothing);
      await pumpApp(t, size: const Size(1100, 1600));
      await _tap(t, find.byIcon(Icons.settings_outlined).first);
      expect(_key('share-systems'), findsNothing);
    });
  });

  group('màn của lãnh đạo', () {
    testWidgets('gộp theo hệ thống, lỗi đứng trước, rồi từng người; người chưa có dữ liệu vẫn hiện', (t) async {
      final (_, engine, _) = await _app(t, 'lanh_dao', before: (e) => e.systemsList = shareReports());
      await _tap(t, _key('unit-systems-open'));
      expect(find.textContaining('không phải đánh giá công việc của người đó'), findsOneWidget);
      final a = t.getTopLeft(_key('unit-system-$shareSystemA')).dy;
      final b = t.getTopLeft(_key('unit-system-$shareSystemB')).dy;
      expect(a, lessThan(b), reason: 'hệ thống có người báo lỗi đứng trước');
      expect(find.text('2 không truy cập được'), findsOneWidget);
      expect(find.text('Hệ thống không còn trong danh bạ'), findsOneWidget);
      expect(
        find.descendant(
          of: _key('unit-system-person-${unitAccounts['van_thu']}'),
          matching: find.text('Chưa có dữ liệu'),
        ),
        findsOneWidget,
      );
      await _tap(t, _key('unit-system-$shareSystemA'));
      expect(find.textContaining('Không truy cập được, kiểm khoảng'), findsNWidgets(2));
      expect(find.textContaining('Chưa có kết quả mới trong 24 giờ qua, kiểm khoảng'), findsOneWidget);
      final n = engine.systemsCalls;
      await _tap(t, _key('unit-systems-reload'));
      expect(engine.systemsCalls, n + 1);
      engine.systemsError = const ApiError(code: 'unit.mang', detail: '');
      await _tap(t, _key('unit-systems-reload'));
      expect(find.text('Chưa lấy được trạng thái hệ thống'), findsOneWidget);
      expect(_key('unit-system-$shareSystemA'), findsNothing, reason: 'không giữ số liệu cũ');
    });

    testWidgets('mất vai trò lãnh đạo khi đang mở ⇒ dữ liệu biến mất ngay', (t) async {
      final (_, engine, _) = await _app(t, 'lanh_dao', before: (e) => e.systemsList = shareReports());
      await _tap(t, _key('unit-systems-open'));
      expect(_key('unit-system-$shareSystemA'), findsOneWidget);
      final me = engine.recordList.firstWhere((r) => r.id == unitAccounts['lanh_dao']);
      engine.put('tai_khoan', me.id, me.version + 1, {...unitDocData(me), 'vai_tro': 'cong_chuc'});
      await t.pumpAndSettle();
      expect(_key('unit-system-$shareSystemA'), findsNothing);
      expect(find.text('Chỉ lãnh đạo xem được trang này'), findsOneWidget);
    });

    for (final (role, old) in const [('truong_bo_phan', false), ('cong_chuc', false), ('lanh_dao', true)]) {
      testWidgets('không có lối vào: $role${old ? ', máy chủ cũ' : ''}', (t) async {
        await _app(t, role, before: (e) => e.systemsList = old ? null : shareReports());
        expect(_key('unit-systems-open'), findsNothing);
      });
    }
  });
}
