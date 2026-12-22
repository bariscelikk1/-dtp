import 'dart:io';

import 'package:camera/camera.dart';
import 'package:camera_android_camerax/camera_android_camerax.dart';
import 'package:camera_platform_interface/camera_platform_interface.dart' show CameraPlatform;

import '../clock.dart';
import 'det.dart';

/// Kamera: önizleme + kare akışı; test sırasında kayıt ile birlikte akış.
class Cam {
  CameraController? ctl;
  void Function(Frame f)? onFrame;
  bool rec = false;
  bool? vidOk; // kayıt sırasında takip sürüyor mu? (null: denenmedi)
  int _got = 0; // gelen toplam kare
  bool opening = false; // kayıt açılıyor, kare akışı kısa süre kesik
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
    await _noPhoto();
    await _stream();
  }

  /// Fotoğraf çekmiyoruz: Android'de o akışı kapat. Kalan üç akışı (önizleme,
  /// video, analiz) orta sınıf telefonlar da birlikte taşıyabilir.
  Future<void> _noPhoto() async {
    if (!Platform.isAndroid) return;
    try {
      final p = CameraPlatform.instance;
      // ignore_for_file: invalid_use_of_visible_for_testing_member
      if (p is AndroidCameraCameraX) await p.processCameraProvider?.unbind([p.imageCapture!]);
    } catch (_) {} // olmazsa eklentinin varsayılanıyla devam
  }

  Future<void> _stream() async {
    if (ctl!.value.isStreamingImages) return;
    await ctl!.startImageStream(_on);
  }

  void _on(CameraImage img) {
    final now = clock.ms();
    if (rec) opening = false;
    _got++;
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

  /// Kare akışını geri getirir; olmuyorsa kamerayı kapatıp yeniden açar.
  Future<void> _resume() async {
    opening = false;
    try {
      if (ctl!.value.isRecordingVideo) throw StateError('kayıt kapanmadı');
      await _stream();
    } catch (_) {
      final old = ctl;
      ctl = null;
      try {
        await old?.dispose();
      } catch (_) {}
      try {
        await init();
      } catch (_) {} // Kurulum ekranı yeniden dener
    }
  }

  /// Yeniden kurulumda odak ve pozlama yine otomatik olsun.
  Future<void> unlock() async {
    try {
      await ctl?.setFocusMode(FocusMode.auto);
      await ctl?.setExposureMode(ExposureMode.auto);
    } catch (_) {}
  }

  /// Odak ve pozlamayı kilitler (kurulum sonunda; destek yoksa sessiz geçer).
  Future<void> lock() async {
    try {
      await ctl?.setFocusMode(FocusMode.locked);
      await ctl?.setExposureMode(ExposureMode.locked);
    } catch (_) {}
  }

  /// Kayıt başlar; kare akışı kayıt sırasında da sürer.
  /// Telefon kayıt sırasında kare vermiyorsa kayıt bırakılır: takip
  /// videodan önemlidir (log ve sonuç yine zaman damgalı yazılır).
  Future<void> startRec() async {
    if (vidOk == false) throw StateError('Bu telefonda kayıt sırasında takip yapılamıyor');
    opening = true;
    if (ctl!.value.isStreamingImages) await ctl!.stopImageStream();
    try {
      await ctl!.startVideoRecording(onAvailable: _on);
      rec = true;
    } catch (_) {
      rec = opening = false;
      await _resume(); // kayıt açılamasa da takip sürsün
      rethrow;
    }
    if (vidOk == true) return;
    final n = _got, t = clock.ms();
    while (_got - n < 3 && clock.ms() - t < 3000) {
      await Future.delayed(const Duration(milliseconds: 50));
    }
    vidOk = _got - n >= 3;
    if (vidOk == false) {
      await stopRec();
      opening = false;
      throw StateError('Kayıt sırasında kare gelmiyor');
    }
  }

  /// Kaydı bitirir, video dosyasının yolunu döner.
  Future<String?> stopRec() async {
    if (!rec) return null;
    rec = false;
    try {
      return (await ctl!.stopVideoRecording()).path;
    } finally {
      await _resume(); // video yolu kaybolmasın diye hata fırlatmaz
    }
  }

  /// Kurulumda kısa deneme kaydı: kayıt sırasında takip sürüyor mu?
  Future<bool> tryRec() async {
    if (!ready || rec) return false;
    vidOk = null;
    try {
      await startRec();
      final p = await stopRec();
      if (p != null) await File(p).delete();
    } catch (_) {}
    return vidOk == true;
  }

  Future<void> dispose() async {
    await ctl?.dispose();
    ctl = null;
  }
}
