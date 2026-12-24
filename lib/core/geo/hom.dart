import 'dart:math';

class P {
  final double x, y;
  const P(this.x, this.y);
  static const zero = P(0, 0);
  P operator +(P o) => P(x + o.x, y + o.y);
  P operator -(P o) => P(x - o.x, y - o.y);
  P operator *(double k) => P(x * k, y * k);
  double get len => sqrt(x * x + y * y);
  double dot(P o) => x * o.x + y * o.y;
  Map<String, double> toJson() => {'x': x, 'y': y};
  static P fromJson(Map j) => P((j['x'] as num).toDouble(), (j['y'] as num).toDouble());
}

/// 4 nokta eşleşmesinden homografi (DLT, h33 = 1). 3x3, satır öncelikli.
List<double> homo(List<P> src, List<P> dst) {
  assert(src.length == 4 && dst.length == 4);
  final a = List.generate(8, (_) => List<double>.filled(9, 0));
  for (var i = 0; i < 4; i++) {
    final s = src[i], d = dst[i];
    a[2 * i] = [s.x, s.y, 1, 0, 0, 0, -d.x * s.x, -d.x * s.y, d.x];
    a[2 * i + 1] = [0, 0, 0, s.x, s.y, 1, -d.y * s.x, -d.y * s.y, d.y];
  }
  final h = solve(a);
  return [...h, 1.0];
}

/// Gauss eliminasyonu (kısmi pivot), genişletilmiş matris n x (n+1).
List<double> solve(List<List<double>> a) {
  final n = a.length;
  for (var c = 0; c < n; c++) {
    var piv = c;
    for (var r = c + 1; r < n; r++) {
      if (a[r][c].abs() > a[piv][c].abs()) piv = r;
    }
    if (a[piv][c].abs() < 1e-12) throw StateError('Tekil matris');
    final tmp = a[c];
    a[c] = a[piv];
    a[piv] = tmp;
    for (var r = 0; r < n; r++) {
      if (r == c) continue;
      final f = a[r][c] / a[c][c];
      for (var k = c; k <= n; k++) {
        a[r][k] -= f * a[c][k];
      }
    }
  }
  return List.generate(n, (i) => a[i][n] / a[i][i]);
}

P apply(List<double> h, P p) {
  final w = h[6] * p.x + h[7] * p.y + h[8];
  return P((h[0] * p.x + h[1] * p.y + h[2]) / w,
      (h[3] * p.x + h[4] * p.y + h[5]) / w);
}

/// İşaretçi merkezi: köşegenlerin kesişimi (perspektifte ortalamadan doğru).
P center(List<P> c) {
  final p = c[0], r = c[2] - c[0], q = c[1], s = c[3] - c[1];
  final den = r.x * s.y - r.y * s.x;
  if (den.abs() < 1e-9) {
    return P((c[0].x + c[1].x + c[2].x + c[3].x) / 4,
        (c[0].y + c[1].y + c[2].y + c[3].y) / 4);
  }
  final t = ((q.x - p.x) * s.y - (q.y - p.y) * s.x) / den;
  return p + r * t;
}

double wrap(double deg) {
  var d = deg % 360;
  if (d > 180) d -= 360;
  if (d <= -180) d += 360;
  return d;
}

/// Zemin kurulumu: ID 1 (0,0), ID 2 (W,0), ID 3 (0,D), ID 4 (W,D) cm.
/// x: 1→2 (sağ), y: 1→3 (ileri), z yukarı. Açı +x'ten saat yönünün tersine.
///
/// Yükseklik düzeltmesi: yere göre kurulan homografi, h yüksekliğindeki
/// robot işaretçisini kameranın tam altındaki nokta etrafında sabit bir
/// oranla büyütür (benzerlik dönüşümü). Bu yüzden ölçek kalibrasyonundan
/// gelen tek katsayı [k], mesafeleri doğru verir; açılar zaten korunur.
class Floor {
  final List<double> h; // piksel → cm (z = 0)
  final double w, d;
  double k; // ölçek katsayısı (kalibrasyon)
  bool cal; // ölçek kalibrasyonu yapıldı mı
  final bool approx; // yedek mod: zemin işaretçisi yok, yaklaşık ölçüm
  int front; // işaretçinin hangi kenarı robotun önü: 0/90/180/270

  Floor(this.h, this.w, this.d, {this.k = 1, this.front = 0, this.cal = false, this.approx = false});

  static Floor fromCenters(Map<int, P> px, double w, double d) {
    final src = [px[1]!, px[2]!, px[3]!, px[4]!];
    final dst = [const P(0, 0), P(w, 0), P(0, d), P(w, d)];
    return Floor(homo(src, dst), w, d);
  }

  /// Yedek mod: zemin işaretçisi yok. Robot alanda gezdirilirken toplanan
  /// işaretçi karelerinden ([ms], her biri 4 köşe) hareket düzlemini bulur:
  /// düzlemde her işaretçinin kenarı [size] cm çıkmalıdır. Kameranın odağı
  /// bilinmediği için [foc] × uzun kenar alınır; sonuç yaklaşıktır.
  /// Robot yeterince gezmediyse (en az 40 cm) null döner.
  static Floor? fromMarks(List<List<P>> ms, double fw, double fh, double size, double foc) {
    final f = foc * max(fw, fh);
    final st = max(1, ms.length ~/ 80);
    final l = [
      for (var i = 0; i < ms.length; i += st)
        [for (final p in ms[i]) P((p.x - fw / 2) / f, (p.y - fh / 2) / f)]
    ];
    if (l.isEmpty) return null;
    const pr = [(0, 1), (1, 2), (2, 3), (3, 0), (0, 2), (1, 3)];
    // düzlem: 1/derinlik = a·x + b·y + c
    List<double> pt(List<double> q, P p) {
      final z = 1 / (q[0] * p.x + q[1] * p.y + q[2]);
      return [p.x * z, p.y * z, z];
    }

    List<double> sub(List<double> a, List<double> b) => [for (var i = 0; i < 3; i++) a[i] - b[i]];
    double dot(List<double> a, List<double> b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
    List<double> unit(List<double> v) => [for (final x in v) x / sqrt(dot(v, v))];
    List<double> err(List<double> q) => [
          for (final m in l)
            for (final (i, j) in pr)
              () {
                final d = sub(pt(q, m[i]), pt(q, m[j]));
                return sqrt(dot(d, d)) / (j - i == 2 ? size * sqrt2 : size) - 1;
              }()
        ];
    final side = [for (final m in l) (m[1] - m[0]).len + (m[2] - m[1]).len].reduce((a, b) => a + b) / l.length / 2;
    // yerel çukura düşmemek için birkaç başlangıç eğimi denenir
    var q = <double>[], best = double.infinity;
    for (final sa in [0.0, -0.6, 0.6]) {
      for (final sb in [0.0, -0.6, 0.6]) {
        try {
          final (r, c) = _fit(err, [sa * side / size, sb * side / size, side / size]);
          if (c < best) {
            q = r;
            best = c;
          }
        } on StateError catch (_) {} // tekil başlangıç: sıradakini dene
      }
    }
    if (q.isEmpty) return null;
    // düzlemde eksenler: x = ilk işaretçinin üst kenarı, y = ona dik "yukarı"
    final m = l.first, o = pt(q, center(m));
    final x = unit(sub(pt(q, m[1]), pt(q, m[0])));
    final up = sub(pt(q, m[0]), pt(q, m[3])), k = dot(up, x);
    final y = unit([for (var i = 0; i < 3; i++) up[i] - k * x[i]]);
    final toCm = _inv([x[0], y[0], o[0], x[1], y[1], o[1], x[2], y[2], o[2]]);
    final norm = [1 / f, 0.0, -fw / 2 / f, 0.0, 1 / f, -fh / 2 / f, 0.0, 0.0, 1.0];
    final raw = _mul(toCm, norm);
    // gezilen alanın ortası (150, 150) olsun
    final ps = [for (var i = 0; i < ms.length; i += st) apply(raw, center(ms[i]))];
    final xs = ps.map((p) => p.x), ys = ps.map((p) => p.y);
    final x0 = xs.reduce(min), x1 = xs.reduce(max), y0 = ys.reduce(min), y1 = ys.reduce(max);
    if (P(x1 - x0, y1 - y0).len < 40) return null;
    final h = _mul([1, 0, 150 - (x0 + x1) / 2, 0, 1, 150 - (y0 + y1) / 2, 0, 0, 1], raw);
    return Floor(h, 300, 300, approx: true);
  }

  /// [robot]'un tersi: düzeltilmiş cm konumunun görüntüdeki yeri.
  P toPx(P cm) => apply(_hi, cm * (1 / k));
  late final List<double> _hi = _inv(h);

  /// Kameranın düzlemdeki izdüşümü ve düzleme yüksekliği (odak varsayımıyla).
  (P, double) camera(double fw, double fh, double foc) {
    final f = foc * max(fw, fh), m = _hi; // cm → piksel
    List<double> col(int i) =>
        [(m[i] - fw / 2 * m[i + 6]) / f, (m[i + 3] - fh / 2 * m[i + 6]) / f, m[i + 6]];
    double dot(List<double> a, List<double> b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
    final a = col(0), b = col(1), t = col(2);
    final l = 2 / (sqrt(dot(a, a)) + sqrt(dot(b, b)));
    final r1 = [for (final x in a) x * l], r2 = [for (final x in b) x * l], o = [for (final x in t) x * l];
    final r3 = [
      r1[1] * r2[2] - r1[2] * r2[1],
      r1[2] * r2[0] - r1[0] * r2[2],
      r1[0] * r2[1] - r1[1] * r2[0]
    ];
    return (P(-dot(r1, o), -dot(r2, o)), dot(r3, o).abs());
  }

  /// Yerden [z] cm yüksekteki işaretçinin ölçek katsayısı: 1 - z / kamera
  /// yüksekliği. 100 cm'lik yürütme adımının yerini tutar (hata ~0,3 cm/m).
  double kFor(double z, double fw, double fh, double foc) => 1 - z / camera(fw, fh, foc).$2;

  /// Kutu işaretçisinin robota göre yeri (robot çerçevesinde, cm). Kutu robot
  /// işaretçisinden [dh] cm yüksekteyse kameradan bakışta kayar; düzeltilir.
  P box(P px, P robotPx, double yaw, double dh, (P, double) cam) {
    final (n, ch) = cam;
    final kb = approx ? k * (1 - dh / ch) : k - dh / ch;
    final v = (apply(h, px) - n) * kb - (apply(h, robotPx) - n) * k;
    final a = -yaw * pi / 180;
    return P(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a));
  }

  /// Yerdeki bir noktanın (zemin işaretçisi) dünya konumu.
  P ground(P px) => apply(h, px);

  /// Robot işaretçisi köşelerinden (TL, TR, BR, BL; piksel) konum ve yön.
  (P, double) robot(List<P> c) {
    final w = c.map((p) => apply(h, p) * k).toList();
    final pos = center(w);
    final e = w[1] - w[0]; // işaretçinin üst kenarı (TL→TR)
    final yaw = wrap(atan2(e.y, e.x) * 180 / pi + front);
    return (pos, yaw);
  }

  /// Yerleşim ters mi? Doğru yerleşimde (yukarıdan bakışta 2, 1'in
  /// sağında; 3, 1'in önünde) dünya çerçevesi sağ elli, görüntü ise y
  /// aşağı olduğundan piksel→dünya Jacobian determinantı negatiftir.
  bool get mirrored {
    final c = apply(_inv(h), P(w / 2, d / 2));
    final p0 = apply(h, c), px = apply(h, c + const P(1, 0)), py = apply(h, c + const P(0, 1));
    final a = px - p0, b = py - p0;
    return a.x * b.y - a.y * b.x > 0;
  }

  Map<String, dynamic> toJson() =>
      {'h': h, 'w': w, 'd': d, 'k': k, 'front': front, 'cal': cal, 'approx': approx};

  static Floor fromJson(Map j) => Floor(
        (j['h'] as List).map((e) => (e as num).toDouble()).toList(),
        (j['w'] as num).toDouble(),
        (j['d'] as num).toDouble(),
        k: (j['k'] as num).toDouble(),
        front: (j['front'] as num).toInt(),
        cal: j['cal'] == true,
        approx: j['approx'] == true,
      );
}

/// Levenberg–Marquardt: 3 değişken; en iyi değer ve kare toplamı.
(List<double>, double) _fit(List<double> Function(List<double>) err, List<double> q0) {
  double sq(List<double> e) => e.fold(0, (a, b) => a + b * b);
  var q = q0, e = err(q0), mu = 1e-3;
  final d = q0[2] * 1e-5;
  for (var it = 0; it < 60 && mu < 1e8; it++) {
    final js = [
      for (var c = 0; c < 3; c++)
        () {
          final r = err([for (var i = 0; i < 3; i++) i == c ? q[i] + d : q[i]]);
          return [for (var i = 0; i < r.length; i++) (r[i] - e[i]) / d];
        }()
    ];
    double jj(int a, int b) {
      var s = 0.0;
      for (var i = 0; i < e.length; i++) {
        s += js[a][i] * (b == 3 ? -e[i] : js[b][i]);
      }
      return s;
    }

    final dx = solve([
      for (var r = 0; r < 3; r++) [for (var c = 0; c < 4; c++) jj(r, c) * (r == c ? 1 + mu : 1)]
    ]);
    final n = [for (var i = 0; i < 3; i++) q[i] + dx[i]], en = err(n);
    if (sq(en) < sq(e)) {
      final stop = sq(e) - sq(en) < 1e-12;
      q = n;
      e = en;
      mu /= 5;
      if (stop) break;
    } else {
      mu *= 10;
    }
  }
  return (q, sq(e));
}

/// Kare pikselini saat yönünde [deg] döndürülmüş görüntüye taşır.
P turn(P p, double w, double h, int deg) => switch (deg % 360) {
      90 => P(h - p.y, p.x),
      180 => P(w - p.x, h - p.y),
      270 => P(p.y, w - p.x),
      _ => p,
    };

List<double> _mul(List<double> a, List<double> b) => [
      for (var r = 0; r < 3; r++)
        for (var c = 0; c < 3; c++)
          a[3 * r] * b[c] + a[3 * r + 1] * b[c + 3] + a[3 * r + 2] * b[c + 6],
    ];

/// 3x3 matris tersi.
List<double> _inv(List<double> m) {
  final a = m[0], b = m[1], c = m[2], d = m[3], e = m[4], f = m[5], g = m[6], h = m[7], i = m[8];
  final A = e * i - f * h, B = -(d * i - f * g), C = d * h - e * g;
  final det = a * A + b * B + c * C;
  return [
    A / det, -(b * i - c * h) / det, (b * f - c * e) / det,
    B / det, (a * i - c * g) / det, -(a * f - c * d) / det,
    C / det, -(a * h - b * g) / det, (a * e - b * d) / det,
  ];
}
