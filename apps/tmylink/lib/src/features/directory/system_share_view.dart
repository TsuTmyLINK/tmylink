// Công tắc "Cho lãnh đạo phụ trách xem trạng thái hệ thống của tôi" và hộp đồng ý (CN5B, ADR-0029).
import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../app_scope.dart';
import '../../services/system_share.dart';
import '../../ui/layout.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/feedback.dart';

/// Dựng lại khi chia sẻ đổi. `null` ⇒ máy không ở chế độ Đơn vị. Dùng ở mọi câu nói dữ liệu có rời máy hay không.
class SystemShareBuilder extends StatelessWidget {
  const SystemShareBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, SystemShare? share) builder;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: AppScope.of(context).systemShare,
    builder: (context, share, _) => share == null
        ? builder(context, null)
        : ListenableBuilder(listenable: share, builder: (context, _) => builder(context, share)),
  );
}

/// Hộp đồng ý: ai xem, gửi gì, không gửi gì, dừng thế nào.
Future<bool> confirmSystemShare(BuildContext context) async {
  final l = AppLocalizations.of(context);
  Widget part(String title, String body) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: TsSpace.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: t.titleSmall),
          Text(body, style: t.bodyMedium),
        ],
      ),
    );
  }

  final go = await showDialog<bool>(
    context: context,
    builder: (c) => AppDialog(
      icon: const Icon(Icons.supervisor_account_outlined),
      title: Text(l.shareConfirmTitle),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            part(l.shareWhoTitle, l.shareWho),
            part(l.shareWhatTitle, l.shareWhat),
            part(l.shareNotTitle, l.shareNot),
            part(l.shareStopTitle, l.shareStop),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(c).pop(false), child: Text(l.actionCancel)),
        FilledButton(
          key: const ValueKey('share-confirm'),
          onPressed: () => Navigator.of(c).pop(true),
          child: Text(l.shareConfirm),
        ),
      ],
    ),
  );
  return go ?? false;
}

/// Công tắc trong Cài đặt, mục Chế độ Đơn vị.
class SystemShareSwitch extends StatelessWidget {
  const SystemShareSwitch({super.key});

  Future<void> _toggle(BuildContext context, SystemShare share, bool on) async {
    if (on && !await confirmSystemShare(context)) return;
    if (!context.mounted) return;
    // Hộp đang mở mà đơn vị đổi ⇒ đồng ý không còn đúng đối tượng.
    if (!identical(AppScope.of(context).systemShare.value, share)) return;
    try {
      await share.setOn(on);
    } on Object catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SystemShareBuilder(
      builder: (context, share) {
        if (share == null || !share.visible) return const SizedBox.shrink();
        final nothing = share.on && share.count == 0;
        return SwitchListTile(
          key: const ValueKey('share-systems'),
          secondary: const Icon(Icons.supervisor_account_outlined),
          title: Text(l.shareTitle),
          subtitle: Text(
            share.pendingClear
                ? l.sharePendingClear
                : share.on && share.supported == false
                ? l.shareUnsupported
                : share.on && share.canShare() == false
                ? l.shareRoleNone
                : nothing
                ? l.shareNothing
                : l.shareHelp,
          ),
          value: share.on,
          onChanged: (v) => unawaited(_toggle(context, share, v)),
        );
      },
    );
  }
}
