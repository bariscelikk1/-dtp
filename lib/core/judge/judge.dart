import 'dart:math';

import '../cfg.dart';
import '../geo/hom.dart';
import '../geo/trk.dart';

enum Task { stat, yon, sarj, but }

const taskTr = {
  Task.stat: 'Statik Denge',
  Task.yon: 'Robot Yönlendirmesi',
  Task.sarj: 'Şarj Etme',
  Task.but: 'Bütünleşik Görev',
};

const taskMod = {Task.stat: 'A', Task.yon: 'B', Task.sarj: 'C', Task.but: 'E'};

const taskRule = {
  Task.stat: '30 sn dengede kalmak',
  Task.yon: 'Doğru yön ve 0,8–1,2 m mesafe',
  Task.sarj: 'Şarj başlangıcının 5 sn içinde tespiti',
  Task.but: 'İlaç kutusunun taşınması, istasyona yerleşme ve şarj',
};

/// Öğretilmiş şarj konumu (robot istasyondayken kaydedilir).
class Dock {
  final P p;
  final double yaw, tilt;
  Dock(this.p, this.yaw, this.tilt);
  Map<String, dynamic> toJson() => {'p': p.toJson(), 'yaw': yaw, 'tilt': tilt};
  static Dock fromJson(Map j) => Dock(P.fromJson(j['p']),
      (j['yaw'] as num).toDouble(), (j['tilt'] as num).toDouble());
}

/// Değerlendirmeye giren tek örnek (10 Hz). Log'a da aynen yazılır;
/// böylece kayıttan yeniden değerlendirme aynı sonucu verir.
class Smp {
  final int t; // test başlangıcından beri ms
  final P? p;
  final double? yaw;
  final Mv mv;
  final Dir dir;
  final bool telOk; // telemetri taze mi
  final bool chg;
  final double tilt;
  final int? bat;
  final P? box; // kutunun robota göre yeri (cm, robot çerçevesi)
  final bool shook; // telefon kurulumdan sonra kımıldadı
  final bool camOk; // false: kayıt açılırken kamera kısa süre kare vermiyor
  Smp({
    required this.t,
    this.p,
    this.yaw,
    required this.mv,
    required this.dir,
    required this.telOk,
    required this.chg,
    required this.tilt,
    this.bat,
    this.box,
    this.camOk = true,
    this.shook = false,
  });
}

class Crit {
  final String key, ad, val, lim;
  final bool ok;
  final String note;
  Crit(this.key, this.ad, this.ok, this.val, this.lim, [this.note = '']);
  Map<String, dynamic> toJson() =>
      {'key': key, 'ad': ad, 'ok': ok, 'deger': val, 'esik': lim, 'not': note};
}

class Res {
  final bool pass;
  final List<Crit> crit;
  final Map<String, dynamic> m; // metrikler
  final String end; // manual / auto / timeout
  final String why; // kısa gerekçe
  Res(this.pass, this.crit, this.m, this.end, this.why);
}

String f1(num v) => v.toStringAsFixed(1).replaceAll('.', ',');

/// Görev değerlendirme motoru. Saf ve deterministik: yalnızca [Smp]
/// akışına ve kilitli [Cfg] kopyasına bakar.
class Judge {
  final Task task;
  final Cfg c;
  final Dir want; // Yönlendirme için İleri / Geri
  final Dock? dock;

  Judge(this.task, this.c, {this.want = Dir.fwd, this.dock, this.boxOn = false, this.p0, this.yaw0});

  int n = 0, nVis = 0, nSeen = 0, nTel = 0, tNow = 0;
  P? p0, pLast; // p0: başlamadan hemen önceki yer (kayıt açılırken kare kaçabilir)
  double? yaw0;
  bool shook = false;
  double path = 0, drift = 0;
  bool fell = false;
  int wantSeen = 0;

  // yönlendirme
  bool moved = false;
  int? stillAt;

  // şarj / yerleşme
  int? runAt, arrAt, chgAt, okAt, outAt;
  bool chgPrev = false, charged = false; // charged: istasyonda şarj doğrulandı

  // kutu (ID 6): test başlarken ya da ilk 5 s'de görünüyorsa izlenir
  bool boxOn, boxFell = false, boxGone = false;
  P? box0;
  double boxOff = 0;
  int? _offAt, _goneAt;

  // bütünleşik
  int stage = 0; // 0 hedefe git, 1 hedefte bekle, 2 bölgeye gir, 3 yerleş, 4 şarj
  int? goalStill, goalAt, zoneAt;
  bool waitedStart = true;
  final stagesAt = <String, int>{};

  double get net => (p0 == null || pLast == null) ? 0 : (pLast! - p0!).len;
  double get dist => c.usePath ? path : net;

  bool dockOk(Smp s) {
    final d = dock;
    if (d == null || s.p == null || s.yaw == null || !s.telOk) return false;
    return (s.p! - d.p).len <= c.dockPos &&
        wrap(s.yaw! - d.yaw).abs() <= c.dockYaw &&
        (s.tilt - d.tilt).abs() <= c.dockTilt;
  }

  bool inZone(P p) {
    final d = dock;
    if (d == null) return false;
    final r = p - d.p;
    if (r.len > c.zoneR) return false;
    if (r.len < 1) return true;
    final a = (d.yaw + 180) * pi / 180; // yaklaşma ekseni: istasyonun arkası
    final cosA = r.dot(P(cos(a), sin(a))) / r.len;
    return acos(cosA.clamp(-1.0, 1.0)) * 180 / pi <= c.zoneAng / 2;
  }

  /// true dönerse otomatik bitiş koşulu sağlandı.
  bool feed(Smp s) {
    n++;
    tNow = s.t;
    if (s.telOk) nTel++;
    if (s.shook) shook = true;
    // kayıt açılışındaki boşluk (en çok 4 s) görünürlük oranını bozmasın
    if (s.camOk || s.p != null || s.t > 4000) nVis++;
    if (s.mv == Mv.fall) fell = true;
    if (s.p != null) {
      nSeen++;
      if (p0 == null) {
        p0 = s.p;
        yaw0 = s.yaw;
      }
      if (pLast != null) {
        final step = (s.p! - pLast!).len;
        if (step > 0.5) path += step; // titreşim birikmesin diye ölü bant
      }
      pLast = s.p;
      drift = max(drift, (s.p! - p0!).len);
    }
    if (s.dir == want) wantSeen++;
    if (n == 1) chgPrev = s.chg;
    if (s.box != null && s.t <= 5000) boxOn = true;
    if (boxOn) _box(s);
    if (s.chg && !chgPrev) chgAt ??= s.t;
    if (!s.chg && !charged) chgAt = null; // kısa darbe sayılmaz
    chgPrev = s.chg;
    if (fell) return true;

    switch (task) {
      case Task.stat:
        return s.t >= c.statS * 1000;

      case Task.yon:
        if (net >= 30) moved = true;
        if (s.mv == Mv.still) {
          stillAt ??= s.t;
        } else {
          stillAt = null;
        }
        if (moved && stillAt != null && s.t - stillAt! >= c.stopHold * 1000) {
          return true;
        }
        return false;

      case Task.sarj:
        _dock(s);
        return _chgDone(s);

      case Task.but:
        if (s.t <= c.waitStart * 1000 && s.mv != Mv.still) waitedStart = false;
        switch (stage) {
          case 0:
            if (s.mv == Mv.still && dist >= c.dMin && dist <= c.dMax) {
              goalStill ??= s.t;
              stage = 1;
              stagesAt['hedef'] = s.t;
            }
          case 1:
            if (s.mv != Mv.still) {
              stage = 0;
              goalStill = null;
            } else if (s.t - goalStill! >= c.waitGoal * 1000) {
              goalAt = s.t;
              stage = 2;
              stagesAt['bekleme'] = s.t;
            }
          case 2:
            if (s.p != null && inZone(s.p!)) {
              zoneAt = s.t;
              stage = 3;
              stagesAt['bolge'] = s.t;
            }
          case 3:
            _dock(s);
            if (arrAt != null) {
              stage = 4;
              stagesAt['yerlesme'] = arrAt!;
            }
          default:
            _dock(s);
            return _chgDone(s);
        }
        return false;
    }
  }

  /// Kutu yerinden kaydı mı / görünmez mi oldu? Robot da görünmüyorsa sayılmaz.
  void _box(Smp s) {
    final b = s.box;
    if (b != null) {
      _goneAt = null;
      final d = (b - (box0 ??= b)).len;
      boxOff = max(boxOff, d);
      if (d > c.boxMax) {
        _offAt ??= s.t;
        if (s.t - _offAt! >= 500) boxFell = true;
      } else {
        _offAt = null;
      }
    } else if (s.p == null) {
      _goneAt = null; // robot da görünmüyor: kutu hakkında bilgi yok
    } else {
      _goneAt ??= s.t;
      if (s.t - _goneAt! >= c.boxLostS * 1000) boxGone = true;
    }
  }

  void _dock(Smp s) {
    if (dockOk(s)) {
      runAt ??= s.t;
      outAt = null;
      if (arrAt == null && s.t - runAt! >= c.sitS * 1000) arrAt = runAt;
    } else {
      runAt = null;
      outAt ??= s.t;
      // şarj başlamadan istasyondan gerçekten ayrıldı: sonraki yerleşme yeni sayılır
      if (chgAt == null && s.t - outAt! >= c.sitS * 1000) arrAt = null;
    }
  }

  bool _chgDone(Smp s) {
    if (s.chg && dockOk(s)) {
      okAt ??= s.t;
      if (s.t - okAt! >= c.chgOkS * 1000) charged = true;
      return charged;
    }
    okAt = null;
    return false;
  }

  double get timeout => switch (task) {
        Task.stat => c.statS + 10,
        Task.yon => c.yonTimeout,
        Task.sarj => c.sarjTimeout,
        Task.but => c.butTimeout,
      };

  /// Test bitince hüküm. [end]: manual / auto / timeout.
  Res finish(String end) {
    final cr = <Crit>[];
    final vis = nVis == 0 ? 0.0 : nSeen / nVis;
    final dur = tNow / 1000;

    cr.add(Crit('dusme', 'Denge kaybı yok', !fell, fell ? 'Düştü' : 'Yok', 'Yok'));
    cr.add(Crit('izleme', 'Kamera izleme kanıtı', vis >= c.visMin,
        '%${(vis * 100).round()}', '≥ %${(c.visMin * 100).round()}',
        vis < c.visMin ? 'Kanıt yetersiz: işaretçi yeterince görülmedi' : ''));

    final tel = n == 0 ? 0.0 : nTel / n;
    // telOk yalnız veri gapS'den eskiyse false olur: tek örnek bile kopmadır
    cr.add(Crit('veri', 'Robot verisi sürekli', nTel == n,
        nTel == n ? 'Kopma yok' : 'Koptu (%${(tel * 100).floor()} taze)', '${f1(c.gapS)} s üstü kopma yok'));

    if (shook) {
      cr.add(Crit('telefon', 'Telefon sabit', false, 'Kımıldadı', 'Kımıldamamalı',
          'Kurulum bozuldu; ölçümler güvenilmez'));
    }
    if (boxOn) {
      // test tam biterken düşen kutu da yakalansın
      if (_goneAt != null && tNow - _goneAt! >= 800) boxGone = true;
      if (_offAt != null && tNow - _offAt! >= 200) boxFell = true;
      cr.add(Crit('kutu', 'İlaç kutusu robot üzerinde', !boxFell && !boxGone,
          boxFell ? 'Yerinden kaydı (${f1(boxOff)} cm)' : boxGone ? 'Görünmez oldu' : 'Yerinde',
          '≤ ${f1(c.boxMax)} cm kayma',
          boxGone && !boxFell ? 'Robot görünürken kutu işaretçisi görülmedi' : ''));
    }

    switch (task) {
      case Task.stat:
        cr.add(Crit('sure', 'Dengede kalma süresi', dur >= c.statS - c.tolS,
            '${f1(dur)} s', '≥ ${f1(c.statS)} s (±${f1(c.tolS)} s)'));
        cr.add(Crit('kayma', 'Başlangıçtan sapma', drift <= c.driftMax,
            '${f1(drift)} cm', '≤ ${f1(c.driftMax)} cm'));

      case Task.yon:
        final d = dist;
        cr.add(Crit('mesafe', c.usePath ? 'Yol uzunluğu' : 'Kat edilen mesafe (net)',
            d >= c.dMin && d <= c.dMax, '${f1(d)} cm',
            '${f1(c.dMin)}–${f1(c.dMax)} cm'));
        var ang = 180.0;
        if (p0 != null && pLast != null && yaw0 != null && net > 1) {
          final v = pLast! - p0!;
          final r = (yaw0! + (want == Dir.back ? 180 : 0)) * pi / 180;
          ang = acos((v.dot(P(cos(r), sin(r))) / v.len).clamp(-1.0, 1.0)) * 180 / pi;
        }
        cr.add(Crit('yon', 'Doğru yön (${dirTr(want)})',
            ang <= c.dirTol && wantSeen > 0, '${f1(ang)}° sapma',
            '≤ ${f1(c.dirTol)}°',
            wantSeen == 0 ? 'Canlı yön bilgisinde ${dirTr(want)} hiç görülmedi' : ''));

      case Task.sarj:
      case Task.but:
        if (task == Task.but) {
          cr.add(Crit('hedef', 'Hedefe gitme (~1 m)', stagesAt.containsKey('hedef'),
              stagesAt.containsKey('hedef') ? 'Ulaşıldı' : 'Ulaşılmadı',
              '${f1(c.dMin)}–${f1(c.dMax)} cm'));
          cr.add(Crit('bekle', 'Hedefte bekleme', goalAt != null,
              goalAt != null ? 'Beklendi' : 'Beklenmedi', '${f1(c.waitGoal)} s'));
          cr.add(Crit('bolge', 'Yaklaşma bölgesine giriş', zoneAt != null,
              zoneAt != null ? 'Girdi' : 'Girmedi',
              '${f1(c.zoneR)} cm, ${f1(c.zoneAng)}°'));
        }
        cr.add(Crit('yerles', 'İstasyona yerleşme', arrAt != null,
            arrAt != null ? '${f1(arrAt! / 1000)}. s' : 'Yerleşmedi',
            '±${f1(c.dockPos)} cm, ±${f1(c.dockYaw)}°, eğim ±${f1(c.dockTilt)}°'));
        double? lag;
        if (arrAt != null && chgAt != null) lag = (chgAt! - arrAt!) / 1000;
        final ok = charged && lag != null && lag.abs() <= c.chgWin;
        cr.add(Crit('sarj', 'Şarj başlangıcı', ok,
            lag != null ? (lag < 0 ? '${f1(-lag)} s önce' : '${f1(lag)} s sonra') : (chgAt == null ? 'Başlamadı' : 'Yerleşmeden önce'),
            '≤ ${f1(c.chgWin)} s',
            '1 Hz örnekleme nedeniyle ±1 s belirsizlik'));
    }

    final pass = cr.every((x) => x.ok) && (end != 'timeout' || task == Task.stat);
    final bad = cr.where((x) => !x.ok).map((x) => x.ad).toList();
    final why = pass
        ? 'Tüm ölçütler sağlandı'
        : end == 'timeout' && bad.isEmpty
            ? 'Süre doldu'
            : 'Sağlanmayan: ${bad.join(', ')}';

    return Res(pass, cr, {
      'sure_s': dur,
      'net_cm': net,
      'yol_cm': path,
      'sapma_cm': drift,
      'gorunur': vis,
      'baslangic': p0?.toJson(),
      'son': pLast?.toJson(),
      'varis_ms': arrAt,
      'sarj_ms': chgAt,
      'asamalar': stagesAt,
      'basta_bekledi': task == Task.but ? waitedStart : null,
      'kutu': boxOn ? 'işaretçiyle izlendi' : 'otomatik doğrulanmadı (jüri gözlemi)',
    }, end, why);
  }
}
