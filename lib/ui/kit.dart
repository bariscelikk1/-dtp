import 'dart:math';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../core/geo/hom.dart';
import '../core/judge/judge.dart';

// ---------------- Tema ----------------

const navy = Color(0xFF1B2F55);
const accent = Color(0xFFE0A526);
const okC = Color(0xFF2E7D4F);
const badC = Color(0xFFC0392B);
const warnC = Color(0xFFD68910);

ThemeData theme(Brightness b) {
  final cs = ColorScheme.fromSeed(seedColor: navy, brightness: b, secondary: accent);
  return ThemeData(
    useMaterial3: true,
    colorScheme: cs,
    brightness: b,
    appBarTheme: AppBarTheme(
      backgroundColor: b == Brightness.light ? navy : cs.surface,
      foregroundColor: Colors.white,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: cs.outlineVariant),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );
}

const tab = [FontFeature.tabularFigures()];

// ---------------- Küçük bileşenler ----------------

/// Büyük, titremeyen sayı (tabular rakam).
class Big extends StatelessWidget {
  final String label, value;
  final String? unit;
  final Color? color;
  final double size;
  const Big(this.label, this.value, {super.key, this.unit, this.color, this.size = 30});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: t.labelMedium?.copyWith(color: t.bodySmall?.color)),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(value,
                style: TextStyle(
                    fontSize: size,
                    fontWeight: FontWeight.w700,
                    color: color,
                    fontFeatures: tab)),
            if (unit != null) ...[
              const SizedBox(width: 4),
              Text(unit!, style: t.titleSmall),
            ],
          ],
        ),
      ],
    );
  }
}

/// Durum çipi: renk + ikon + metin (renk tek başına anlam taşımaz).
class Tag extends StatelessWidget {
  final String text;
  final bool? ok; // null = uyarı
  const Tag(this.text, this.ok, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = ok == null ? warnC : (ok! ? okC : badC);
    final i = ok == null ? Icons.warning_amber_rounded : (ok! ? Icons.check_circle : Icons.cancel);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.withValues(alpha: 0.5)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(i, size: 18, color: c),
        const SizedBox(width: 6),
        Text(text, style: TextStyle(color: c, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

class Sim extends StatelessWidget {
  const Sim({super.key});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: warnC,
        padding: const EdgeInsets.all(6),
        child: const Text('SİMÜLASYON — resmî sonuç değildir',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
      );
}

/// Büyük GEÇTİ / KALDI.
class Verdict extends StatelessWidget {
  final bool pass;
  final double size;
  const Verdict(this.pass, {super.key, this.size = 56});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 28),
        decoration: BoxDecoration(
          color: (pass ? okC : badC).withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: pass ? okC : badC, width: 2),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(pass ? Icons.verified : Icons.block, color: pass ? okC : badC, size: size * 0.8),
          const SizedBox(width: 12),
          Text(pass ? 'GEÇTİ' : 'KALDI',
              style: TextStyle(
                  fontSize: size, fontWeight: FontWeight.w800, color: pass ? okC : badC)),
        ]),
      );
}

// ---------------- Üstten harita ----------------

/// Test alanını, robot izini, istasyon bölgesini yukarıdan gösterir.
class MapView extends StatelessWidget {
  final double w, d;
  final List<P> trail;
  final P? pos;
  final double? yaw;
  final Dock? dock;
  final double zoneR, zoneAng;
  const MapView({
    super.key,
    required this.w,
    required this.d,
    required this.trail,
    this.pos,
    this.yaw,
    this.dock,
    this.zoneR = 30,
    this.zoneAng = 90,
  });

  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: max(0.5, w / max(1, d)),
        child: CustomPaint(painter: _MapPaint(this, Theme.of(context).colorScheme)),
      );
}

class _MapPaint extends CustomPainter {
  final MapView v;
  final ColorScheme cs;
  _MapPaint(this.v, this.cs);

  @override
  void paint(Canvas c, Size s) {
    final sc = min(s.width / v.w, s.height / v.d);
    // dünya y ekseni "ileri"; ekranda yukarı çizilir
    Offset o(P p) => Offset(p.x * sc, s.height - p.y * sc);
    final r = Rect.fromLTWH(0, s.height - v.d * sc, v.w * sc, v.d * sc);
    c.drawRect(r, Paint()..color = cs.surfaceContainerHighest);
    c.drawRect(r, Paint()
      ..style = PaintingStyle.stroke
      ..color = cs.outline);
    final grid = Paint()..color = cs.outlineVariant.withValues(alpha: 0.5);
    for (var x = 0.0; x <= v.w; x += 50) {
      c.drawLine(o(P(x, 0)), o(P(x, v.d)), grid);
    }
    for (var y = 0.0; y <= v.d; y += 50) {
      c.drawLine(o(P(0, y)), o(P(v.w, y)), grid);
    }
    final dk = v.dock;
    if (dk != null) {
      final a = (dk.yaw + 180) * pi / 180;
      final half = v.zoneAng / 2 * pi / 180;
      final path = Path()..moveTo(o(dk.p).dx, o(dk.p).dy);
      for (var t = -half; t <= half + 1e-6; t += half / 8) {
        path.lineTo(o(dk.p + P(cos(a + t), sin(a + t)) * v.zoneR).dx,
            o(dk.p + P(cos(a + t), sin(a + t)) * v.zoneR).dy);
      }
      path.close();
      c.drawPath(path, Paint()..color = accent.withValues(alpha: 0.25));
      c.drawCircle(o(dk.p), 6, Paint()..color = accent);
    }
    if (v.trail.length > 1) {
      final p = Path()..moveTo(o(v.trail.first).dx, o(v.trail.first).dy);
      for (final q in v.trail.skip(1)) {
        p.lineTo(o(q).dx, o(q).dy);
      }
      c.drawPath(
          p,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = cs.primary);
      c.drawCircle(o(v.trail.first), 5, Paint()..color = cs.primary.withValues(alpha: 0.5));
    }
    final ps = v.pos;
    if (ps != null) {
      c.drawCircle(o(ps), 9, Paint()..color = cs.primary);
      if (v.yaw != null) {
        final a = v.yaw! * pi / 180;
        c.drawLine(o(ps), o(ps + P(cos(a), sin(a)) * (18 / sc)),
            Paint()
              ..strokeWidth = 4
              ..color = accent);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}
