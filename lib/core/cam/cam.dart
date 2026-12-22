import 'dart:io';

import 'package:camera/camera.dart';

import '../clock.dart';
import 'det.dart';

/// Kamera: önizleme + kare akışı; test sırasında kayıt ile birlikte akış.
class Cam {
  CameraController? ctl;
  void Function(Frame f)? onFrame;
  bool rec = false;
  int fps = 0;
  int _n = 0, _t0 = 0;

  bool get ready => ctl?.value.isInitialized ?? false;

  Future<void> init() async {
    final cams = await availableCameras();
    final back = cams.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.back,
      orElse: () => cams.first,
    );
    ctl = CameraController(
      back,
      ResolutionPreset.high, // 1280x720
      enableAudio: false,
      imageFormatGroup:
          Platform.isAndroid ? ImageFormatGroup.yuv420 : ImageFormatGroup.bgra8888,
    );
    await ctl!.initialize();
    await _stream();
  }

  Future<void> _stream() async {
    if (ctl!.value.isStreamingImages) return;
    await ctl!.startImageStream(_on);
  }

  void _on(CameraImage img) {
    final now = clock.ms();
    _n++;
    if (now - _t0 >= 1000) {
      fps = _n;
      _n = 0;
      _t0 = now;
    }
    final p = img.planes.first;
    final bgra = img.format.group == ImageFormatGroup.bgra8888;
    onFrame?.call(Frame(img.width, img.height, p.bytesPerRow, bgra, p.bytes, now));
  }

  /// Odak ve pozlamayı kilitler (kurulum sonunda; destek yoksa sessiz geçer).
  Future<void> lock() async {
    try {
      await ctl?.setFocusMode(FocusMode.locked);
      await ctl?.setExposureMode(ExposureMode.locked);
    } catch (_) {}
  }

  /// Kayıt başlar; kare akışı kayıt sırasında da sürer.
  Future<void> startRec() async {
    if (ctl!.value.isStreamingImages) await ctl!.stopImageStream();
    try {
      await ctl!.startVideoRecording(onAvailable: _on);
      rec = true;
    } catch (_) {
      await _stream(); // kayıt açılamasa da takip sürsün
      rec = false;
      rethrow;
    }
  }

  /// Kaydı bitirir, video dosyasının yolunu döner.
  Future<String?> stopRec() async {
    if (!rec) return null;
    rec = false;
    try {
      return (await ctl!.stopVideoRecording()).path;
    } finally {
      try {
        await _stream();
      } catch (_) {} // akış açılamasa da video yolu kaybolmasın
    }
  }

  Future<void> dispose() async {
    await ctl?.dispose();
    ctl = null;
  }
}
