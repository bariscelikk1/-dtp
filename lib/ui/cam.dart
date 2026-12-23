import 'dart:io';
import 'dart:math';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/geo/hom.dart';
import '../core/st.dart';
import '../main.dart';
import 'kit.dart';

/// Canlı kamera önizlemesi + üstüne robot kutusu, yön oku ve iz.
class CamView extends StatelessWidget {
  const CamView({super.key});

  /// Kare pikselleri önizlemede kaç derece dönük? (Android ham kare verir.)
  static int _rot(CameraController c) {
    if (Platform.isIOS) return 0; // iOS kareyi zaten dik verir
    final v = c.value;
    final o = v.isRecordingVideo
        ? (v.recordingOrientation ?? v.deviceOrientation)
        : (v.lockedCaptureOrientation ?? v.deviceOrientation);
    final d = switch (o) {
      DeviceOrientation.portraitUp => 0,
      DeviceOrientation.landscapeLeft => 90,
      DeviceOrientation.portraitDown => 180,
      DeviceOrientation.landscapeRight => 270,
    };
    return (c.description.sensorOrientation - d + 360) % 360;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: st,
        builder: (context, _) => _view(context),
      );

  Widget _view(BuildContext context) {
    final c = st.cam.ctl;
    if (st.camSim) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: ColoredBox(
            color: const Color(0xFF39404D),
            child: Stack(fit: StackFit.expand, children: [
              CustomPaint(painter: CamPaint(rot: 0, sim: true)),
              const Align(
                alignment: Alignment.topLeft,
                child: Padding(
                  padding: EdgeInsets.all(8),
                  child: Text('Kamera simülasyonu açık', style: TextStyle(color: Colors.white70)),
                ),
              ),
            ]),
          ),
        ),
      );
    }
    if (c == null || !st.cam.ready) {
      return Container(
        height: 200,
        alignment: Alignment.center,
        color: Colors.black12,
        child: Text(st.camErr ?? 'Kamera hazırlanıyor…', textAlign: TextAlign.center),
      );
    }
    return ConstrainedBox(
      // dikey tutuşta önizleme ekranı kaplamasın
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.45),
      child: Center(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: CameraPreview(c, child: CustomPaint(painter: CamPaint(rot: _rot(c)))),
        ),
      ),
    );
  }
}

/// Bindirme çizimi. Tüm noktalar kare pikselinde; [rot] ile ekrana döner.
class CamPaint extends CustomPainter {
  final int rot;
  final bool sim;
  CamPaint({required this.rot, this.sim = false});

  static const robotC = Color(0xFF35E07A), floorC = Color(0xFF5BB8FF);

  @override
  void paint(Canvas c, Size s) {
    final fw = sim ? 1280.0 : st.fw, fh = sim ? 720.0 : st.fh;
    final rw = rot % 180 == 0 ? fw : fh, rh = rot % 180 == 0 ? fh : fw;
    // önizleme ve kare oranı farklıysa uzun kenarlar çakışır, kısa kenar kırpılır
    final k = max(s.width, s.height) / max(rw, rh);
    Offset o(P p) {
      final q = turn(p, fw, fh, rot);
      return Offset(s.width / 2 + (q.x - rw / 2) * k, s.height / 2 + (q.y - rh / 2) * k);
    }

    c.clipRect(Offset.zero & s);
    Paint line(Color col, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w
      ..color = col;
    void poly(List<P> l, Paint p, {double grow = 1}) {
      final m = center(l);
      c.drawPath(Path()..addPolygon([for (final q in l) o(m + (q - m) * grow)], true), p);
    }

    void label(String t, Offset at, Color col) {
      final tp = TextPainter(
        text: TextSpan(
            text: t,
            style: TextStyle(color: col, fontSize: 12, fontWeight: FontWeight.w700,
                shadows: const [Shadow(blurRadius: 3)])),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(c, at);
    }

    final f = sim ? St.simFloor : st.floor;
    // --- robotun izi (yalnız test sürerken; harita sonrasını da gösterir) ---
    if (f != null && (st.run != null || st.live) && st.trail.length > 1) {
      c.drawPath(Path()..addPolygon([for (final p in st.trail) o(f.toPx(p))], false), line(accent, 3));
    }

    // --- zemin köşeleri ---
    if (sim) {
      final q = [P.zero, P(f!.w, 0), P(f.w, f.d), P(0, f.d)];
      poly([for (final p in q) f.toPx(p)], line(floorC, 2));
    }
    for (final m in sim ? const <Never>[] : st.marks) {
      if (m.id >= 1 && m.id <= 4) {
        poly(m.c, line(floorC, 2));
        label('ID ${m.id}', o(m.mid) + const Offset(8, -18), floorC);
      } else if (m.id == 6) {
        poly(m.c, line(accent, 3), grow: 1.3);
        label('ID 6 kutu', o(m.mid) + const Offset(10, -20), accent);
      }
    }

    // --- robot kutusu + yön oku ---
    List<P>? box;
    P? pos;
    double? yaw;
    if (sim) {
      pos = st.trk.pos ?? const P(100, 50);
      yaw = st.trk.yaw ?? 90;
      final a = yaw * pi / 180, u = P(cos(a), sin(a)) * 9, v = P(-sin(a), cos(a)) * 9;
      box = [for (final q in [u + v, u - v, P.zero - u - v, v - u]) f!.toPx(pos + q)];
    } else if (st.robotMark case final r?) {
      box = r.c;
      if (f != null) (pos, yaw) = f.robot(r.c);
    }
    if (box == null) return;
    poly(box, line(Colors.black54, 6), grow: sim ? 1 : 1.5);
    poly(box, line(robotC, 3), grow: sim ? 1 : 1.5);
    final bc = o(center(box)), rr = [for (final q in box) (o(q) - bc).distance].reduce(max);
    label('ID 0', bc + Offset(-rr * 1.5 - 34, -8), robotC);
    if (f == null || pos == null || yaw == null) return;
    final a = yaw * pi / 180, d = P(cos(a), sin(a));
    final p0 = o(f.toPx(pos)), p1 = o(f.toPx(pos + d * 22));
    final v = p1 - p0;
    if (v.distance < 4) return;
    final n = v / v.distance, side = Offset(-n.dy, n.dx);
    final head = Path()
      ..addPolygon([p1 + n * 8, p1 - n * 6 + side * 8, p1 - n * 6 - side * 8], true);
    c.drawLine(p0, p1, line(Colors.black54, 7));
    c.drawLine(p0, p1, line(accent, 4));
    c.drawPath(head, Paint()..color = accent);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}
