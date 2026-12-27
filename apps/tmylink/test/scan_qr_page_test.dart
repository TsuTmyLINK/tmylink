import 'package:camera/camera.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tmylink/l10n/app_localizations.dart';
import 'package:tmylink/src/features/unit/scan_qr_page.dart';

void main() {
  testWidgets('không mở được camera: báo lỗi bằng tiếng Việt, không văng', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('vi'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ScanQrPage(
          scan: ({required width, required height, required rowStride, required luma}) async => null,
          title: 'Quét mã',
          help: 'Đưa mã vào khung',
          findCameras: () async => throw CameraException('CameraAccessDenied', null),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l = AppLocalizations.of(tester.element(find.byType(Scaffold)));
    expect(tester.takeException(), isNull);
    expect(find.text(l.scanCameraDenied), findsOneWidget);
  });

  testWidgets('máy không có camera: báo không có camera', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('vi'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ScanQrPage(
          scan: ({required width, required height, required rowStride, required luma}) async => null,
          title: 'Quét mã',
          help: 'Đưa mã vào khung',
          findCameras: () async => const [],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l = AppLocalizations.of(tester.element(find.byType(Scaffold)));
    expect(find.text(l.scanCameraNone), findsOneWidget);
  });
}
