import 'dart:math';

class P {
  final double x, y;
  const P(this.x, this.y);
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
  int front; // işaretçinin hangi kenarı robotun önü: 0/90/180/270

  Floor(this.h, this.w, this.d, {this.k = 1, this.front = 0, this.cal = false});

  static Floor fromCenters(Map<int, P> px, double w, double d) {
    final src = [px[1]!, px[2]!, px[3]!, px[4]!];
    final dst = [const P(0, 0), P(w, 0), P(0, d), P(w, d)];
    return Floor(homo(src, dst), w, d);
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
      {'h': h, 'w': w, 'd': d, 'k': k, 'front': front, 'cal': cal};

  static Floor fromJson(Map j) => Floor(
        (j['h'] as List).map((e) => (e as num).toDouble()).toList(),
        (j['w'] as num).toDouble(),
        (j['d'] as num).toDouble(),
        k: (j['k'] as num).toDouble(),
        front: (j['front'] as num).toInt(),
        cal: j['cal'] == true,
      );
}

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
