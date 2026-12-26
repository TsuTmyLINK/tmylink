// Màn của lãnh đạo: trạng thái hệ thống trong phạm vi phụ trách (CN5B, ADR-0029). Hỏi thẳng máy chủ mỗi lần mở, chỉ nằm trong bộ nhớ của trang.

import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../app_scope.dart';
import '../../bridge/generated/api/unit_sync.dart' show UnitPersonSystems;
import '../../data/directory_repository.dart' show HealthState;
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/feedback.dart';
import '../../ui/widgets/page_title.dart';
import '../directory/my_systems.dart' show myStatusMaxAge;
import '../directory/system_share_view.dart';
import '../documents/document_labels.dart';
import 'unit_nudge.dart' show unitTime;
import 'unit_work_controller.dart';
import 'unit_work_model.dart';

/// Một người báo về một hệ thống. [state] `null` ⇒ lần kiểm cuối đã quá 24 giờ, không còn nói lên trạng thái hiện tại.
typedef UnitSystemSeen = ({UnitPerson person, HealthState? state, DateTime at});

/// Một hệ thống và mọi người báo về nó, trạng thái xấu đứng trước.
@immutable
final class UnitSystemReport {
  const UnitSystemReport({required this.id, required this.name, required this.seen});

  final String id;

  /// Rỗng ⇒ mã không còn trong danh bạ của máy lãnh đạo.
  final String name;
  final List<UnitSystemSeen> seen;

  int count(HealthState? s) => seen.where((x) => x.state == s).length;
}

int _rank(HealthState? s) => switch (s) {
  HealthState.down => 0,
  HealthState.slow => 1,
  HealthState.up => 2,
  null => 3,
};

/// Gộp câu trả lời của máy chủ. Người không còn trên máy này (vừa xoá) bị bỏ; [people] giữ cả người chưa có dữ liệu.
({List<UnitSystemReport> systems, List<(UnitPerson, List<UnitSystemReport>)> people}) groupUnitSystems(
  UnitSnapshot snap,
  List<UnitPersonSystems> data,
  Map<String, String> names,
  DateTime now,
) {
  final from = now.subtract(myStatusMaxAge).millisecondsSinceEpoch;
  final bySystem = <String, List<UnitSystemSeen>>{};
  final people = [
    for (final d in data)
      if (d.account != snap.me.id)
        if (snap.people[d.account] case final p?) (p, d.systems),
  ]..sort((a, b) => a.$1.name.compareTo(b.$1.name));
  for (final (p, systems) in people) {
    for (final s in systems) {
      (bySystem[s.systemId] ??= []).add((
        person: p,
        state: s.checkedMs < from ? null : s.state,
        at: DateTime.fromMillisecondsSinceEpoch(s.checkedMs, isUtc: true),
      ));
    }
  }
  final reports = [
    for (final MapEntry(:key, :value) in bySystem.entries)
      UnitSystemReport(
        id: key,
        name: names[key] ?? '',
        seen: value
          ..sort((a, b) {
            final r = _rank(a.state).compareTo(_rank(b.state));
            return r != 0 ? r : a.person.name.compareTo(b.person.name);
          }),
      ),
  ];
  reports.sort((a, b) {
    for (final s in const [HealthState.down, HealthState.slow]) {
      final d = b.count(s).compareTo(a.count(s));
      if (d != 0) return d;
    }
    return a.name.compareTo(b.name);
  });
  final byId = {for (final r in reports) r.id: r};
  return (
    systems: reports,
    people: [
      for (final (p, systems) in people) (p, [for (final s in systems) byId[s.systemId]!]),
    ],
  );
}

void openUnitSystems(BuildContext context, UnitWorkController c) {
  final route = MaterialPageRoute<void>(
    builder: (_) => UnitWorkScope(controller: c, child: const UnitSystemsPage()),
  );
  c.trackPage(route);
  unawaited(Navigator.of(context).push(route));
}

/// Lối vào ở màn chính của lãnh đạo; ẩn khi máy chủ chưa hỗ trợ.
class UnitSystemsEntry extends StatelessWidget {
  const UnitSystemsEntry({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = UnitWorkScope.of(context);
    return SystemShareBuilder(
      builder: (context, share) => share == null || !share.canView() || share.supported != true
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: TsSpace.s4),
              child: Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  key: const ValueKey('unit-systems-open'),
                  leading: const Icon(Icons.monitor_heart_outlined),
                  title: Text(l.uwSystemsTitle),
                  subtitle: Text(l.uwSystemsEntryHelp),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openUnitSystems(context, c),
                ),
              ),
            ),
    );
  }
}

class UnitSystemsPage extends StatefulWidget {
  const UnitSystemsPage({super.key});

  @override
  State<UnitSystemsPage> createState() => _UnitSystemsPageState();
}

class _UnitSystemsPageState extends State<UnitSystemsPage> {
  UnitWorkController? _c;
  List<UnitPersonSystems>? _data;
  Map<String, String> _names = const {};
  Object? _error;
  bool _loading = false;

  /// Lượt tải mới nhất; trả lời của lượt cũ hơn bị bỏ.
  int _turn = 0;

  /// Phạm vi lúc tải: vai trò, phụ trách, bộ phận của từng người. Đổi ⇒ bỏ dữ liệu cũ, hỏi lại máy chủ.
  String? _scope;

  UnitSnapshot? get _snap {
    final s = _c?.snapshot;
    return s != null && s.role == UnitRole.leader ? s : null;
  }

  static String _scopeOf(UnitSnapshot s) => [
    s.me.oversees.join('+'),
    for (final p in s.people.values) '${p.id}:${p.dept}:${p.role.name}:${p.active}',
  ].join('|');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _c = UnitWorkScope.of(context);
    final s = _snap;
    final scope = s == null ? null : _scopeOf(s);
    if (scope == _scope) return;
    _scope = scope;
    _data = null;
    if (scope == null) {
      _turn++;
      _loading = false;
    } else {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final turn = ++_turn;
    _loading = true;
    _error = null;
    final directory = AppScope.of(context).repository;
    try {
      final (d, s) = (_c!.repo.systemsStatus(), directory.systems());
      await Future.wait([d, s]);
      final (data, systems) = (await d, await s);
      if (!mounted || turn != _turn) return;
      setState(() {
        _data = data ?? const [];
        _names = {for (final s in systems) s.id: s.name};
        _loading = false;
      });
    } on Object catch (e) {
      if (!mounted || turn != _turn) return;
      setState(() {
        // Không giữ số liệu cũ: phạm vi của lãnh đạo có thể vừa đổi.
        _data = null;
        _error = e;
        _loading = false;
      });
    }
  }

  void _reload() {
    unawaited(_load());
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final snap = _snap;
    final data = _data;
    return Scaffold(
      appBar: AppBar(
        title: PageTitle(l.uwSystemsTitle, style: Theme.of(context).appBarTheme.titleTextStyle, header: false),
        actions: [
          if (snap != null)
            IconButton(
              key: const ValueKey('unit-systems-reload'),
              tooltip: l.uwSystemsReload,
              onPressed: _loading ? null : _reload,
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: SafeArea(
        child: snap == null
            ? EmptyState(icon: Icons.lock_outline, title: l.uwSystemsNoAccess)
            : _error != null
            ? EmptyState(
                icon: Icons.cloud_off_outlined,
                title: l.uwSystemsFailed,
                body: describeError(l, _error!),
                action: FilledButton(onPressed: _reload, child: Text(l.uwRetry)),
              )
            : data == null
            ? const Center(child: CircularProgressIndicator())
            : _list(context, snap, data),
      ),
    );
  }

  Widget _list(BuildContext context, UnitSnapshot snap, List<UnitPersonSystems> data) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final p = context.palette;
    final g = groupUnitSystems(snap, data, _names, AppScope.of(context).platform.now());
    // Dựng dần: đơn vị 200 người và danh bạ hàng trăm hệ thống vẫn cuộn mượt.
    final rows = <Widget Function()>[
      () => Text(l.uwSystemsNote, style: t.bodyMedium?.copyWith(color: p.textSecondary)),
      () => _heading(t, l.uwSystemsBySystem),
      if (g.systems.isEmpty) () => Text(l.uwSystemsNone, style: t.bodyMedium),
      for (final r in g.systems) () => _SystemCard(report: r, snap: snap),
      () => _heading(t, l.uwSystemsByPerson),
      if (g.people.isEmpty) () => Text(l.uwSystemsNobody, style: t.bodyMedium),
      for (final (person, systems) in g.people) () => _PersonRow(person: person, systems: systems, snap: snap),
    ];
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: ListView.builder(
          padding: const EdgeInsets.all(TsSpace.s4),
          itemCount: rows.length,
          itemBuilder: (_, i) => rows[i](),
        ),
      ),
    );
  }

  Widget _heading(TextTheme t, String text) => Padding(
    padding: const EdgeInsets.only(top: TsSpace.s4, bottom: TsSpace.s2),
    child: Semantics(header: true, child: Text(text, style: t.titleMedium)),
  );
}

String _name(AppLocalizations l, UnitSystemReport r) => r.name.isEmpty ? l.uwSystemsUnknown : r.name;

(String, Color, IconData) _stateLook(AppLocalizations l, TsPalette p, HealthState? s) => switch (s) {
  HealthState.up => (l.uwSystemsUp, p.success, Icons.check_circle_outline),
  HealthState.slow => (l.uwSystemsSlow, p.warning, Icons.speed),
  HealthState.down => (l.uwSystemsDown, p.danger, Icons.error_outline),
  null => (l.uwSystemsStale, p.textSecondary, Icons.help_outline),
};

class _SystemCard extends StatelessWidget {
  const _SystemCard({required this.report, required this.snap});

  final UnitSystemReport report;
  final UnitSnapshot snap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final r = report;
    final chips = [
      (r.count(HealthState.down), l.mineDown(r.count(HealthState.down)), p.danger, Icons.error_outline),
      (r.count(HealthState.slow), l.mineSlow(r.count(HealthState.slow)), p.warning, Icons.speed),
      (r.count(HealthState.up), l.mineUp(r.count(HealthState.up)), p.success, Icons.check_circle_outline),
      (r.count(null), l.uwSystemsStaleCount(r.count(null)), p.textSecondary, Icons.help_outline),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: TsSpace.s2),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          key: ValueKey('unit-system-${r.id}'),
          shape: const Border(),
          title: Text(_name(l, r), style: t.titleSmall),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: TsSpace.s1),
            child: Wrap(
              spacing: TsSpace.s2,
              runSpacing: TsSpace.s1,
              children: [
                for (final (n, label, color, icon) in chips)
                  if (n > 0) StatusChip(label: label, color: color, icon: icon),
              ],
            ),
          ),
          childrenPadding: const EdgeInsets.fromLTRB(TsSpace.s4, 0, TsSpace.s4, TsSpace.s3),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final s in r.seen)
              Padding(
                padding: const EdgeInsets.only(top: TsSpace.s2),
                child: _seen(context, l, p, t, s),
              ),
          ],
        ),
      ),
    );
  }

  Widget _seen(BuildContext context, AppLocalizations l, TsPalette p, TextTheme t, UnitSystemSeen s) {
    final (label, color, icon) = _stateLook(l, p, s.state);
    final dept = snap.deptName(s.person.dept);
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: TsSpace.s2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text([s.person.name, dept].where((x) => x.isNotEmpty).join(' · '), style: t.bodyMedium),
                Text(l.uwSystemsSeenAt(label, unitTime(s.at)), style: t.bodySmall?.copyWith(color: p.textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.person, required this.systems, required this.snap});

  final UnitPerson person;
  final List<UnitSystemReport> systems;
  final UnitSnapshot snap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    HealthState? of(UnitSystemReport r) => r.seen.firstWhere((s) => s.person.id == person.id).state;
    final dept = snap.deptName(person.dept);
    final muted = t.bodySmall?.copyWith(color: p.textSecondary);
    return MergeSemantics(
      key: ValueKey('unit-system-person-${person.id}'),
      child: Container(
        margin: const EdgeInsets.only(bottom: TsSpace.s2),
        padding: const EdgeInsets.all(TsSpace.s3),
        decoration: BoxDecoration(
          color: p.bgSurface,
          border: Border.all(color: p.border),
          borderRadius: BorderRadius.circular(TsRadius.md),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(person.name, style: t.titleSmall),
            if (dept.isNotEmpty) Text(dept, style: muted),
            if (systems.isEmpty) Text(l.uwSystemsNoData, style: t.bodyMedium?.copyWith(color: p.textSecondary)),
            for (final s in const [HealthState.down, HealthState.slow, HealthState.up, null])
              if (systems.where((r) => of(r) == s).toList() case final list when list.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: TsSpace.s1),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(_stateLook(l, p, s).$3, size: 18, color: _stateLook(l, p, s).$2),
                      const SizedBox(width: TsSpace.s2),
                      Expanded(
                        child: Text(
                          l.uwSystemsList(_stateLook(l, p, s).$1, list.map((r) => _name(l, r)).join(', ')),
                          style: t.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
