import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

/// Tüm eşikler ve ayarlar. [AYAR] işaretli değerler gerçek robotla
/// ilk denemeden sonra ekipçe ayarlanacak.
class Cfg {
  // --- Bağlantı (ŞART §5.2) ---
  double gapS = 2.0; // bu süreden uzun telemetri boşluğu = kopma

  // --- Sınıflandırma [AYAR] ---
  double win = 0.6; // pencere (s)
  double spdOn = 6, spdOff = 3; // cm/s
  double omOn = 12, omOff = 6; // °/s
  double holdOn = 0.3, holdOff = 0.4; // s
  double recOn = 6, recOff = 3; // ° (toparlanma)
  double fallTilt = 30; // ° (düştü)
  double lostS = 1.0; // işaretçi bu kadar görünmezse "izleme kaybı"

  // --- Statik denge ---
  double statS = 30; // ŞART
  double tolS = 2; // ŞART ±2 s
  double driftMax = 30; // cm [AYAR]

  // --- Yönlendirme ---
  double dMin = 80, dMax = 120; // cm ŞART
  bool usePath = false; // false: net yer değiştirme
  double dirTol = 25; // ° [AYAR]
  double stopHold = 3; // s [AYAR]
  double yonTimeout = 45; // s [AYAR]

  // --- Şarj ---
  double chgWin = 5; // s ŞART
  double dockPos = 6; // cm [AYAR]
  double dockYaw = 20; // ° [AYAR]
  double dockTilt = 4; // ° [AYAR]
  double sitS = 1.0; // s yerleşme süresi [AYAR]
  double chgOkS = 3; // s şarj doğrulama [AYAR]
  double sarjTimeout = 60; // s [AYAR]

  // --- Bütünleşik ---
  double waitStart = 5; // s, bilgi (§5.3)
  double waitGoal = 5; // s, hükme dahil (Ö5)
  double zoneR = 30, zoneAng = 90; // ŞART §4.3
  double butTimeout = 180; // s [AYAR]

  // --- Genel ---
  double visMin = 0.9; // izleme görünürlük oranı [AYAR]
  double markH = 15; // robot işaretçisi yüksekliği (cm) [AYAR]
  double robotMark = 8, floorMark = 7; // cm (EKİP)
  double boxDh = 0; // cm, kutu işaretçisi robot işaretçisinden ne kadar yüksekte
  double boxMax = 8; // cm, kutu bundan çok kayarsa düştü sayılır [AYAR]
  double boxLostS = 3; // s, kutu bu kadar görünmezse kanıt yok [AYAR]
  double foc = 0.75; // yedek mod: odak / uzun kenar [AYAR]

  Map<String, dynamic> toJson() => {
        'gapS': gapS, 'win': win, 'spdOn': spdOn, 'spdOff': spdOff,
        'omOn': omOn, 'omOff': omOff, 'holdOn': holdOn, 'holdOff': holdOff,
        'recOn': recOn, 'recOff': recOff, 'fallTilt': fallTilt, 'lostS': lostS,
        'statS': statS, 'tolS': tolS, 'driftMax': driftMax,
        'dMin': dMin, 'dMax': dMax, 'usePath': usePath, 'dirTol': dirTol,
        'stopHold': stopHold, 'yonTimeout': yonTimeout,
        'chgWin': chgWin, 'dockPos': dockPos, 'dockYaw': dockYaw,
        'dockTilt': dockTilt, 'sitS': sitS, 'chgOkS': chgOkS,
        'sarjTimeout': sarjTimeout, 'waitStart': waitStart,
        'waitGoal': waitGoal, 'zoneR': zoneR, 'zoneAng': zoneAng,
        'butTimeout': butTimeout, 'visMin': visMin, 'markH': markH,
        'robotMark': robotMark, 'floorMark': floorMark,
        'boxMax': boxMax, 'boxDh': boxDh, 'boxLostS': boxLostS, 'foc': foc,
      };

  static Cfg fromJson(Map<String, dynamic> j) {
    final c = Cfg();
    double d(String k, double v) => (j[k] as num?)?.toDouble() ?? v;
    c.gapS = d('gapS', c.gapS);
    c.win = d('win', c.win);
    c.spdOn = d('spdOn', c.spdOn);
    c.spdOff = d('spdOff', c.spdOff);
    c.omOn = d('omOn', c.omOn);
    c.omOff = d('omOff', c.omOff);
    c.holdOn = d('holdOn', c.holdOn);
    c.holdOff = d('holdOff', c.holdOff);
    c.recOn = d('recOn', c.recOn);
    c.recOff = d('recOff', c.recOff);
    c.fallTilt = d('fallTilt', c.fallTilt);
    c.lostS = d('lostS', c.lostS);
    c.statS = d('statS', c.statS);
    c.tolS = d('tolS', c.tolS);
    c.driftMax = d('driftMax', c.driftMax);
    c.dMin = d('dMin', c.dMin);
    c.dMax = d('dMax', c.dMax);
    c.usePath = j['usePath'] as bool? ?? c.usePath;
    c.dirTol = d('dirTol', c.dirTol);
    c.stopHold = d('stopHold', c.stopHold);
    c.yonTimeout = d('yonTimeout', c.yonTimeout);
    c.chgWin = d('chgWin', c.chgWin);
    c.dockPos = d('dockPos', c.dockPos);
    c.dockYaw = d('dockYaw', c.dockYaw);
    c.dockTilt = d('dockTilt', c.dockTilt);
    c.sitS = d('sitS', c.sitS);
    c.chgOkS = d('chgOkS', c.chgOkS);
    c.sarjTimeout = d('sarjTimeout', c.sarjTimeout);
    c.waitStart = d('waitStart', c.waitStart);
    c.waitGoal = d('waitGoal', c.waitGoal);
    c.zoneR = d('zoneR', c.zoneR);
    c.zoneAng = d('zoneAng', c.zoneAng);
    c.butTimeout = d('butTimeout', c.butTimeout);
    c.visMin = d('visMin', c.visMin);
    c.markH = d('markH', c.markH);
    c.robotMark = d('robotMark', c.robotMark);
    c.floorMark = d('floorMark', c.floorMark);
    c.boxMax = d('boxMax', c.boxMax);
    c.boxDh = d('boxDh', c.boxDh);
    c.boxLostS = d('boxLostS', c.boxLostS);
    c.foc = d('foc', c.foc);
    return c;
  }

  /// Test başlarken alınan kilitli kopya.
  Cfg snap() => Cfg.fromJson(toJson());

  String hash() => sha256.convert(utf8.encode(canon(toJson()))).toString();

  static Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/cfg.json');
  }

  static Future<Cfg> load() async {
    try {
      final f = await _file();
      if (await f.exists()) {
        return Cfg.fromJson(jsonDecode(await f.readAsString()));
      }
    } catch (_) {}
    return Cfg();
  }

  Future<void> save() async {
    final f = await _file();
    await f.writeAsString(jsonEncode(toJson()));
  }
}

/// Kanonik JSON: anahtarlar sıralı, boşluksuz.
String canon(Object? v) {
  if (v is Map) {
    final keys = v.keys.map((e) => e.toString()).toList()..sort();
    return '{${keys.map((k) => '${jsonEncode(k)}:${canon(v[k])}').join(',')}}';
  }
  if (v is List) return '[${v.map(canon).join(',')}]';
  return jsonEncode(v);
}
