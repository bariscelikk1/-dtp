import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../core/geo/hom.dart';
import '../core/judge/judge.dart' show f1;
import '../core/rec/pdf.dart';
import '../core/rec/rec.dart';
import 'kit.dart';

/// Kaydın ayrıntısı: doğrulama rozeti, video, grafikler ve iz (salt okunur).
class Detail extends StatefulWidget {
  final String id;
  final double w, d;
  const Detail({super.key, required this.id, required this.w, required this.d});
  @override
  State<Detail> createState() => _DetailState();
}

class _DetailState extends State<Detail> {
  List<LogRow> log = [];
  File? video;
  bool ready = false;
  String? chk; // null: sürüyor, '': sağlam, diğer: hata

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await Recs.byId(widget.id);
    if (r != null) {
      try {
        log = await readLog(r.log);
      } catch (_) {}
      if (await r.video.exists()) video = r.video;
    }
    if (!mounted) return;
    setState(() => ready = true);
    String s;
    try {
      final m = await Recs.check(widget.id);
      s = m.containsKey(widget.id) ? (m[widget.id] ?? '') : 'Kayıt bulunamadı';
    } catch (e) {
      s = 'Doğrulanamadı: $e';
    }
    if (mounted) setState(() => chk = s);
  }

  Widget _h(String t) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(t, style: Theme.of(context).textTheme.titleMedium),
      );

  @override
  Widget build(BuildContext context) {
    if (!ready) {
      return const Padding(
          padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
    }
    final pts = [for (final e in log) if (e.x != null && e.y != null) P(e.x!, e.y!)];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _h('Doğrulama'),
      chk == null
          ? const Tag('Doğrulanıyor…', null)
          : chk!.isEmpty
              ? const Tag('Kayıt sağlam (değiştirilmemiş)', true)
              : Text('✗ $chk', style: const TextStyle(color: badC, fontWeight: FontWeight.w700)),
      _h('Video'),
      video == null ? const Text('Bu kayıtta video yok.') : Vid(video!),
      if (log.length > 1) ...[
        _h('Eğim – zaman'),
        Line([for (final e in log) (e.t, e.tilt)], unit: '°', color: navyOf(context), mid: true),
        _h('Hız – zaman'),
        Line(speeds(log), unit: 'cm/s', color: navyOf(context)),
      ],
      if (pts.length > 1) ...[
        _h('İz'),
        MapView(w: widget.w, d: widget.d, trail: pts, pos: pts.last),
      ],
    ]);
  }
}

Color navyOf(BuildContext c) => Theme.of(c).colorScheme.primary;

/// Kayıt videosu: oynat / duraklat ve ileri-geri sarma.
class Vid extends StatefulWidget {
  final File file;
  const Vid(this.file, {super.key});
  @override
  State<Vid> createState() => _VidState();
}

class _VidState extends State<Vid> {
  late final c = VideoPlayerController.file(widget.file);
  String? err;

  @override
  void initState() {
    super.initState();
    c.initialize().then((_) {
      if (mounted) setState(() {});
    }).catchError((Object e) {
      if (mounted) setState(() => err = 'Video açılamadı: $e');
    });
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (err != null) return Text(err!, style: const TextStyle(color: badC));
    if (!c.value.isInitialized) {
      return const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()));
    }
    return Column(children: [
      ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.5),
        child: Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: AspectRatio(aspectRatio: c.value.aspectRatio, child: VideoPlayer(c)),
          ),
        ),
      ),
      ValueListenableBuilder(
        valueListenable: c,
        builder: (_, v, __) => Row(children: [
          IconButton(
            iconSize: 36,
            tooltip: v.isPlaying ? 'Duraklat' : 'Oynat',
            icon: Icon(v.isPlaying ? Icons.pause_circle : Icons.play_circle),
            onPressed: () async {
              if (v.isPlaying) return c.pause();
              if (v.position >= v.duration) await c.seekTo(Duration.zero);
              await c.play();
            },
          ),
          Expanded(child: VideoProgressIndicator(c, allowScrubbing: true)),
          const SizedBox(width: 8),
          Text('${f1(v.position.inMilliseconds / 1000)} / ${f1(v.duration.inMilliseconds / 1000)} s',
              style: const TextStyle(fontFeatures: tab)),
        ]),
      ),
    ]);
  }
}

/// Tek serilik çizgi grafik: x = saniye.
class Line extends StatelessWidget {
  final List<(double, double)> pts;
  final String unit;
  final Color color;
  final bool mid; // sıfır ortada (± değerler)
  const Line(this.pts, {super.key, required this.unit, required this.color, this.mid = false});

  @override
  Widget build(BuildContext context) => pts.length < 2
      ? const Text('Yeterli veri yok.')
      : SizedBox(
          height: 170,
          width: double.infinity,
          child: CustomPaint(painter: _LinePaint(this, Theme.of(context).colorScheme)),
        );
}

class _LinePaint extends CustomPainter {
  final Line l;
  final ColorScheme cs;
  _LinePaint(this.l, this.cs);

  /// Eksen için yuvarlak üst sınır.
  static double nice(double v) {
    for (final n in [1, 2, 5, 10, 20, 30, 50, 100, 200, 500]) {
      if (v <= n) return n.toDouble();
    }
    return v;
  }

  @override
  void paint(Canvas c, Size s) {
    const left = 58.0, bot = 20.0, top = 8.0;
    final w = s.width - left - 8, h = s.height - bot - top;
    final tMax = max(1.0, l.pts.last.$1);
    final hi = nice(l.pts.map((p) => p.$2.abs()).reduce(max)), lo = l.mid ? -hi : 0.0;
    Offset o(double t, double v) =>
        Offset(left + t / tMax * w, top + (hi - v.clamp(lo, hi)) / (hi - lo) * h);
    void txt(String t, Offset at, {bool right = false}) {
      final p = TextPainter(
          text: TextSpan(text: t, style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
          textDirection: TextDirection.ltr)
        ..layout();
      p.paint(c, at - Offset(right ? p.width : p.width / 2, right ? p.height / 2 : 0));
    }

    final grid = Paint()..color = cs.outlineVariant;
    String n(double v) => v == v.roundToDouble() ? '${v.round()}' : f1(v);
    for (final v in [lo, (lo + hi) / 2, hi]) {
      c.drawLine(o(0, v), o(tMax, v), grid);
      txt('${n(v)} ${l.unit}', o(0, v) - const Offset(6, 0), right: true);
    }
    for (final t in [0.0, tMax / 2]) {
      txt('${n(t)} s', Offset(o(t, lo).dx, s.height - bot + 4));
    }
    txt('${n(tMax)} s', Offset(o(tMax, lo).dx + 8, s.height - bot / 2 + 2), right: true);
    c.drawPath(
        Path()..addPolygon([for (final p in l.pts) o(p.$1, p.$2)], false),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..color = l.color);
  }

  @override
  bool shouldRepaint(covariant _LinePaint old) => old.l != l || old.cs != cs;
}
