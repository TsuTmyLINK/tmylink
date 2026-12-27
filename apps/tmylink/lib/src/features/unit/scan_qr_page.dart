import 'dart:async';

import 'package:camera/camera.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';

/// Giải mã một khung ảnh xám ⇒ nội dung QR được nhận, `null` khi không thấy.
typedef QrLumaScanner = Future<String?> Function({
  required int width,
  required int height,
  required int rowStride,
  required List<int> luma,
});

/// Quét mã QR bằng camera sau (Android). Chỉ đọc kênh độ sáng của khung hình trong bộ nhớ, giải mã bằng Rust; không ghi
/// âm, không lưu ảnh. Trả nội dung đầu tiên [scan] nhận.
class ScanQrPage extends StatefulWidget {
  const ScanQrPage({
    super.key,
    required this.scan,
    required this.title,
    required this.help,
    this.findCameras = availableCameras,
  });

  final QrLumaScanner scan;
  final String title;
  final String help;
  final Future<List<CameraDescription>> Function() findCameras;

  @override
  State<ScanQrPage> createState() => _ScanQrPageState();
}

class _ScanQrPageState extends State<ScanQrPage> {
  CameraController? _camera;
  bool _busy = false;
  bool _found = false;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_init());
  }

  Future<void> _init() async {
    try {
      final cams = await widget.findCameras();
      if (cams.isEmpty) throw CameraException('none', null);
      final back = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cams.first);
      final c = CameraController(
        back,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      await c.initialize();
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() => _camera = c);
      await c.startImageStream(_onFrame);
    } on CameraException catch (e) {
      if (mounted) {
        // Lấy câu chữ ở đây, không ở đầu hàm: `initState` chưa được đọc `Localizations`.
        final l = AppLocalizations.of(context);
        setState(
          () => _error = e.code.contains('Denied') || e.code.contains('denied') ? l.scanCameraDenied : l.scanCameraNone,
        );
      }
    }
  }

  Future<void> _onFrame(CameraImage img) async {
    final now = DateTime.now();
    if (_busy || _found || now.difference(_last) < const Duration(milliseconds: 250) || img.planes.isEmpty) return;
    _busy = true;
    _last = now;
    try {
      final y = img.planes.first;
      final uri = await widget.scan(width: img.width, height: img.height, rowStride: y.bytesPerRow, luma: y.bytes);
      if (uri != null && !_found && mounted) {
        _found = true;
        await _camera?.stopImageStream();
        if (mounted) Navigator.of(context).pop(uri);
      }
    } on Object {
      // Khung hỏng/không giải mã được ⇒ thử khung sau.
    } finally {
      _busy = false;
    }
  }

  @override
  void dispose() {
    unawaited(_camera?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _camera;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_error!, textAlign: TextAlign.center),
              ),
            )
          : c == null || !c.value.isInitialized
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(child: Center(child: CameraPreview(c))),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(widget.help, textAlign: TextAlign.center),
                ),
              ],
            ),
    );
  }
}
