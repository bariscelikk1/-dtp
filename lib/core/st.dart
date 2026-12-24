import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart' show ChangeNotifier, ThemeMode, ValueNotifier;
import 'package:path_provider/path_provider.dart';

import 'ble/ctl.dart';
import 'ble/sim_tel.dart';
import 'ble/tel.dart';
import 'ble/wifi_tel.dart';
import 'cam/cam.dart';
import 'cam/det.dart';
import 'cfg.dart';
import 'clock.dart';
import 'geo/hom.dart';
import 'geo/trk.dart';
import 'judge/judge.dart';
import 'o5.dart';
import 'rec/rec.dart';

/// Uygulamanın tek durum nesnesi: telemetri, kamera, kurulum, test.
class St extends ChangeNotifier {
  Cfg cfg = Cfg();
  final hub = Hub();
  final cam = Cam();
  final det = Det();
  late Trk trk;

  // --- Kurulum profili ---
  Floor? floor;
  Dock? dock;
  bool camSim = false; // kamera yerine sahte robot hareketi
  final mode = ValueNotifier(ThemeMode.system); // tema
  double markZ = 0; // ID 0'ın yerden yüksekliği (cm); 0 = bilinmiyor
  String host = botHosts.first; // robotun son adresi

  /// Simülasyonda çizim için sahte kamera (1280x720, eğik bakış).
  static final simFloor = Floor.fromCenters(const {
    1: P(240, 660), 2: P(1040, 660), 3: P(380, 110), 4: P(900, 110),
  }, 200, 170);

  // --- Canlı algılama ---
  List<Marker> marks = [];
  double fw = 1280, fh = 720; // son karenin boyutu
  P? boxOff; // kutunun robota göre yeri (cm)
  int _boxAt = 0;
  (P, double)? _camPos; // kameranın yeri (kutu yüksekliği düzeltmesi)
  int fps = 0, _fn = 0, _ft = 0;
  bool phoneMoved = false;
  String? camErr;

  // kurulum toplama
  final _floorBuf = <int, List<P>>{};
  final _markBuf = <List<P>>[];
  bool collecting = false;
  final _robotBuf = <(int, P, double)>[]; // son 1,5 s
  int _robotAt = 0, _moved = 0;
  bool starting = false, _opening = false;

  // --- Test ---
  Run? run;
  Map<String, dynamic>? lastRes;
  final trail = <P>[]; // canlı iz (cm)
  bool live = false; // Canlı Takip ekranı açık
  double livePath = 0; // canlı takipte gidilen yol (cm)
  Timer? _liveT;

  /// Test olmadan takip. Kamera simülasyonunda robot daire çizer.
  void startLive() {
    if (busy) return;
    live = true;
    trk = Trk(cfg);
    trail.clear();
    livePath = 0;
    _liveT?.cancel();
    _liveT = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!camSim || busy) return;
      final t = clock.ms(), a = t / 1000 * 0.5;
      trk.feed(t, P(100 + 45 * cos(a), 85 + 45 * sin(a)), wrap(a * 180 / pi + 90));
      _liveAdd();
      notifyListeners();
    });
  }

  void stopLive() {
    live = false;
    _liveT?.cancel();
    if (busy) return;
    trail.clear();
    trk = Trk(cfg);
  }

  void clearLive() {
    trail.clear();
    livePath = 0;
    notifyListeners();
  }

  void _liveAdd() {
    final p = trk.pos;
    if (!live || busy || p == null) return;
    final d = trail.isEmpty ? 0.0 : (p - trail.last).len;
    if (trail.isNotEmpty && d <= 1) return; // titreşim birikmesin
    trail.add(p);
    livePath += d;
    if (trail.length > 3000) trail.removeAt(1); // ilk nokta (başlangıç) kalsın
  }

  /// Robot işaretçisi yerden yüksekte olduğu için konum sabit kayar.
  /// Mesafeyi etkilemez; haritada köşelere göre doğru yeri göstermek içindir.
  P get shift {
    final f = floor;
    if (camSim || f == null || f.approx) return P.zero;
    return (_camPos ??= f.camera(fw, fh, cfg.foc)).$1 * (1 - f.k);
  }
  O5? o5; // açık Ö5 oturumu (yalnız Bütünleşik Görev)
  bool useO5 = false;

  /// Dışarıdan (ör. [Run]) dinleyicileri uyarmak için; notifyListeners korumalı.
  void poke() => notifyListeners();

  Future<void> init() async {
    cfg = await Cfg.load();
    hub.gapS = cfg.gapS;
    trk = Trk(cfg);
    await _loadSetup();
    hub.data.listen((t) => trk.tel(t));
    hub.addListener(notifyListeners);
    try {
      await Recs.sealOrphans();
    } catch (_) {} // kayıt sorunu kamerayı engellemesin
    final ses = await O5Store.all();
    if (ses.isNotEmpty && !ses.last.full) o5 = ses.last; // yarım oturum sürsün
    try {
      await det.start();
      det.out.listen((e) => _onMarks(e.$1, e.$2));
      cam.onFrame = (f) {
        fw = f.w.toDouble();
        fh = f.h.toDouble();
        det.push(f);
      };
    } catch (e) {
      camErr = 'Kamera başlatılamadı: $e';
    }
    await openCam();
  }

  /// Kamerayı açar; izin sonradan verilirse tekrar çağrılır.
  Future<void> openCam() async {
    if (cam.ready || _opening) return;
    _opening = true;
    try {
      await cam.init();
      camErr = null;
    } catch (e) {
      camErr = 'Kamera başlatılamadı: $e';
    }
    _opening = false;
    notifyListeners();
  }

  // ---------------- Telemetri ----------------

  // Test sürerken kaynak değiştirilemez (sim/gerçek karışmasın).
  bool get busy => run != null || starting;

  Future<void> useSim(Scn s) async {
    if (!busy) await hub.use(SimTel(s));
  }

  Future<void> useSrc(TelSrc s) async => busy ? s.stop() : hub.use(s);

  /// Robotun kumandası; yalnız Wi-Fi bağlantısında var.
  Ctl? get bot {
    final s = hub.src;
    return s is WifiTel ? s.ctl : null;
  }

  Future<void> wifi(String h) async {
    if (h.isEmpty || busy) return;
    host = h;
    _saveSetup();
    await hub.use(WifiTel(h));
  }

  bool get simOn => hub.sim && camSim;

  /// Tek anahtar: robot verisi ve kamera birlikte simülasyon / gerçek.
  Future<void> setSim(bool v) async {
    if (busy) return;
    setCamSim(v);
    if (v) {
      await useSim(Scn.normal);
    } else if (hub.sim) {
      await hub.drop();
    }
    notifyListeners();
  }

  void setCamSim(bool v) {
    if (busy) return;
    camSim = v;
    marks = [];
    boxOff = null;
    trail.clear();
    trk = Trk(cfg);
    notifyListeners();
  }

  void setMode(ThemeMode m) {
    mode.value = m;
    _saveSetup();
  }

  // ---------------- Kamera / işaretçi ----------------

  int _markAt = 0;
  bool get _live => clock.ms() - _markAt <= 1000; // kare akışı sürüyor mu

  Marker? get robotMark {
    if (!_live) return null;
    for (final m in marks) {
      if (m.id == 0) return m;
    }
    for (final m in marks) {
      if (m.id == 5) return m;
    }
    return null;
  }

  /// Kutu işaretçisi (ID 6) şu an görünüyor mu?
  bool get boxSeen => camSim || (boxOff != null && clock.ms() - _boxAt <= 700);

  Set<int> get seenIds => _live ? marks.map((m) => m.id).toSet() : {};

  void _onMarks(int t, List<Marker> ms) {
    if (camSim) return;
    marks = ms;
    _markAt = clock.ms();
    _fn++;
    if (t - _ft >= 1000) {
      fps = _fn;
      _fn = 0;
      _ft = t;
    }
    if (collecting) {
      for (final m in ms) {
        if (m.id >= 1 && m.id <= 4) (_floorBuf[m.id] ??= []).add(m.mid);
      }
      if (robotMark != null) _markBuf.add(robotMark!.c);
    }
    final f = floor;
    if (f != null && !f.approx) {
      // telefon kımıldadı mı? (yerdeki işaretçiler beklenen yerde mi)
      final exp = {1: const P(0, 0), 2: P(f.w, 0), 3: P(0, f.d), 4: P(f.w, f.d)};
      final seen = ms.where((m) => exp[m.id] != null);
      if (seen.any((m) => (f.ground(m.mid) - exp[m.id]!).len > 2)) {
        if (++_moved >= 10 && !phoneMoved) {
          run?.event('telefon_kimildadi');
          phoneMoved = true;
        }
      } else if (seen.isNotEmpty) {
        _moved = 0;
      }
    }
    final r = robotMark;
    if (f != null && r != null) {
      final (p, y) = f.robot(r.c);
      trk.feed(t, p, y);
      if (t - _robotAt > 500) _robotBuf.clear(); // eski konum karışmasın
      _robotAt = t;
      _robotBuf.add((t, p, y));
      _robotBuf.removeWhere((e) => t - e.$1 > 1500);
      for (final m in ms.where((m) => m.id == 6)) {
        boxOff = f.box(m.mid, r.mid, y, cfg.boxDh, _camPos ??= f.camera(fw, fh, cfg.foc));
        _boxAt = t;
      }
      _liveAdd();
    } else {
      trk.feed(t, null, null);
    }
    notifyListeners();
  }

  // ---------------- Kurulum adımları ----------------

  void startFloor() {
    _floorBuf.clear();
    _markBuf.clear();
    cam.unlock();
    collecting = true;
    notifyListeners();
  }

  /// 30 kare medyanı ile zemin işaretçilerini sabitler.
  String? makeFloor(double w, double d) {
    collecting = false;
    if (busy) return 'Test sürüyor';
    for (final id in [1, 2, 3, 4]) {
      if ((_floorBuf[id]?.length ?? 0) < 10) {
        return 'ID $id yeterince görülmedi. Dört köşe işaretçisi de görüntüde olmalı.';
      }
    }
    final px = {for (final id in [1, 2, 3, 4]) id: _med(_floorBuf[id]!)};
    final f = Floor.fromCenters(px, w, d);
    if (f.mirrored) {
      return 'İşaretçi yerleşimi ters: 1 ve 2 arka kenarda, 2 numara 1\'in sağında, '
          '3 numara 1\'in önünde olmalı.';
    }
    f.front = floor?.front ?? 0; // işaretçi robotta aynı duruyor
    if (markZ > 0) {
      final k = f.kFor(markZ, fw, fh, cfg.foc);
      if (!(k > 0.6 && k < 1)) {
        return 'Robottaki işaretin yüksekliği ya da köşe ölçüleri yanlış görünüyor.';
      }
      f.k = k;
      f.cal = true;
    }
    _setFloor(f);
    return null;
  }

  static P _med(List<P> l) {
    final xs = l.map((e) => e.x).toList()..sort();
    final ys = l.map((e) => e.y).toList()..sort();
    return P(xs[xs.length ~/ 2], ys[ys.length ~/ 2]);
  }

  /// Yedek mod: zemin işaretçisi olmadan, robot işaretçisinin boyutundan.
  String? makeApprox() {
    collecting = false;
    if (busy) return 'Test sürüyor';
    if (_markBuf.length < 30) return 'Robot işaretçisi (ID 0) yeterince görülmedi.';
    try {
      final f = Floor.fromMarks(_markBuf, fw, fh, cfg.robotMark, cfg.foc);
      if (f == null) return 'Robot az gezdi. Ölçüm sürerken en az 50 cm ileri ve yana götürün.';
      if (f.h.any((x) => !x.isFinite)) throw StateError('ölçüm');
      _setFloor(f);
    } catch (_) {
      return 'İşaretçi düzgün ölçülemedi, tekrar deneyin.';
    }
    return null;
  }

  void _setFloor(Floor f) {
    floor = f;
    _camPos = null;
    boxOff = null;
    trk = Trk(cfg);
    trail.clear();
    livePath = 0;
    dock = null; // zemin değişti, eski şarj konumu geçersiz
    phoneMoved = false;
    _moved = 0;
    _robotBuf.clear();
    _saveSetup();
    notifyListeners();
  }

  /// Son karelerdeki robot konumu ortalaması (kalibrasyon için).
  (P, double)? robotAvg() {
    // en az ~1 s'lik, robot yerindeyken alınmış veri gerekir
    if (_robotBuf.length < 4 || _robotBuf.last.$1 - _robotBuf.first.$1 < 900) return null;
    if (clock.ms() - _robotAt > 700) return null;
    var x = 0.0, y = 0.0, sx = 0.0, sy = 0.0;
    for (final (_, p, a) in _robotBuf) {
      x += p.x;
      y += p.y;
      sx += cos(a * pi / 180);
      sy += sin(a * pi / 180);
    }
    final n = _robotBuf.length;
    final m = P(x / n, y / n);
    if (_robotBuf.any((e) => (e.$2 - m).len > 4)) return null; // hareket ediyor
    return (m, atan2(sy, sx) * 180 / pi);
  }

  /// Ölçek kalibrasyonu: A ve B noktaları arası gerçek [real] cm.
  String? setScale(P a, P b, double real) {
    final f = floor;
    if (busy) return 'Test sürüyor';
    if (f == null) return 'Önce zemin kurulumu yapılmalı';
    final m = (b - a).len;
    if (m < 20) return 'İki nokta birbirine çok yakın';
    final k = f.k * real / m;
    if (k < 0.6 || k > (f.approx ? 1.6 : 1.1)) {
      return 'Ölçek katsayısı beklenmedik (${k.toStringAsFixed(3)}). '
          'Mesafeyi ve işaretçi yerleşimini kontrol edin.';
    }
    f.k = k;
    f.cal = true;
    trail.clear();
    livePath = 0;
    _robotBuf.clear();
    dock = null; // eski ölçekle öğretilen şarj konumu geçersiz
    _saveSetup();
    notifyListeners();
    return null;
  }

  void setFront(int deg) {
    if (busy) return;
    if (floor?.front != deg) dock = null; // yön değişti, yeniden öğretilmeli
    floor?.front = deg;
    _robotBuf.clear();
    _saveSetup();
    notifyListeners();
  }

  /// Robot istasyondayken (şarj oluyorken) konumunu öğretir.
  String? teachDock() {
    if (busy) return 'Test sürüyor';
    final a = robotAvg();
    final t = hub.last;
    if (a == null) return 'Robot görünmüyor ya da hareket ediyor; durunca tekrar basın';
    if (t == null || !hub.fresh) return 'Robottan taze veri yok';
    if (t.chg == null) return 'Robottan şarj (CHG) bilgisi gelmiyor';
    if (t.chg != true) return 'Robot şarj olmuyor; önce istasyona doğru yerleştirin';
    dock = Dock(a.$1, a.$2, t.tilt);
    _saveSetup();
    notifyListeners();
    return null;
  }

  bool get setupOk => floor != null || camSim;

  Future<File> _setupFile() async =>
      File('${(await getApplicationDocumentsDirectory()).path}/setup.json');

  Future<void> _saveSetup() async {
    final f = await _setupFile();
    await f.writeAsString(jsonEncode({
      'floor': floor?.toJson(),
      'dock': dock?.toJson(),
      'tema': mode.value.name,
      'host': host,
      'markZ': markZ,
    }));
  }

  Future<void> _loadSetup() async {
    try {
      final f = await _setupFile();
      if (!await f.exists()) return;
      final j = jsonDecode(await f.readAsString());
      if (j['floor'] != null) floor = Floor.fromJson(j['floor']);
      if (j['dock'] != null) dock = Dock.fromJson(j['dock']);
      if (j['host'] is String) host = j['host'];
      markZ = (j['markZ'] as num?)?.toDouble() ?? 0;
      mode.value = ThemeMode.values.asNameMap()[j['tema']] ?? ThemeMode.system;
    } catch (_) {}
  }

  Future<void> saveCfg() async {
    hub.gapS = cfg.gapS;
    if (!busy) trk = Trk(cfg);
    await cfg.save();
    notifyListeners();
  }

  // ---------------- Test ön koşulları ----------------

  List<(String, bool)> checks(Task t) {
    final tl = hub.last;
    final seen = camSim || (robotMark != null && floor != null);
    return [
      ('Kurulum tamam', setupOk),
      if (floor?.approx == true && !camSim)
        ('Yedek mod: ölçüm yaklaşık (kalibrasyon önerilir)', true)
      else
        ('Ölçek kalibrasyonu yapıldı', camSim || floor?.cal == true),
      ('Robot işaretçisi görünüyor', seen),
      if (!camSim) ('Robot yerinde duruyor', robotAvg() != null),
      ('Telefon kımıldamadı (kımıldadıysa zemini yeniden kur)', camSim || !phoneMoved),
      ('Robotta arıza yok', tl?.mode != 'fault'),
      if (t == Task.stat) ('Motorlar açık (robot dengede duruyor)', tl != null && tl.mode != 'idle'),
      ('Robottan taze veri (< ${f1(cfg.gapS)} s)', hub.fresh),
      ('Robot dengede (|eğim| < 3°)', tl != null && tl.tilt.abs() < 3),
      if (t == Task.sarj || t == Task.but)
        ('Şarj konumu öğretildi', dock != null || camSim),
      if (t == Task.sarj) ('Robot şu an şarj olmuyor', tl?.chg == false),
    ];
  }

  bool canStart(Task t) => run == null && !starting && checks(t).every((c) => c.$2);

  // ---------------- Test yaşam döngüsü ----------------

  Future<void> start(Task t, {Dir want = Dir.fwd}) async {
    if (run != null || starting) return; // çift basış iki test açmasın
    starting = true;
    lastRes = null; // önceki sonuç yeni testte açılmasın
    notifyListeners();
    try {
      await _start(t, want);
    } finally {
      starting = false;
      notifyListeners();
    }
  }

  Future<void> _start(Task t, Dir want) async {
    final snap = cfg.snap(); // eşikler bu anda kilitlenir
    final id = DateTime.now().toIso8601String().replaceAll(RegExp(r'[:.]'), '-');
    final w = await RecWrite.open(id);
    if (t == Task.but && useO5 && !hub.sim && !camSim) {
      if (o5 == null || o5!.full) o5 = await O5Store.open();
      await O5Store.add(o5!.sid, id);
      o5!.ids.add(id);
    }
    final boxOn = boxSeen, at = camSim ? null : robotAvg();
    trk = Trk(snap);
    trail.clear();
    if (hub.last != null) trk.tel(hub.last!);
    final simDock = camSim ? Dock(const P(100, 50), 90, 0) : null;
    final r = run = Run(this, t, snap, w, Judge(t, snap, want: want,
        dock: camSim ? simDock : dock, boxOn: boxOn, p0: at?.$1, yaw0: at?.$2));
    r.go(); // t0: "Testi Başlat" anı
    if (!camSim && cam.ready) {
      // test bu sırada biterse end() bunun bitmesini bekler
      r.opened = () async {
        try {
          await cam.startRec();
          r.event('kayit_basladi');
        } catch (_) {
          r.event('kayit_baslamadi');
        }
      }();
      await r.opened;
    }
    notifyListeners();
  }

  Future<void> stop() async => run?.end('manual');
}

/// Bir testin canlı yürütülmesi: 10 Hz örnekleme, değerlendirme, kayıt.
class Run {
  final St st;
  final Task task;
  final Cfg c;
  final RecWrite w;
  final Judge j;
  int t0 = 0;
  final DateTime wall0 = DateTime.now().toUtc();
  Timer? _tm;
  bool done = false;
  final events = <Map<String, dynamic>>[];
  String _evt = '';
  late final bool sim;
  StreamSubscription? _gapSub;
  bool _lostTrk = false;
  Future<void>? opened; // kayıt açılışı

  Run(this.st, this.task, this.c, this.w, this.j);

  int get el => clock.ms() - t0;

  void event(String e) {
    events.add({'t': el, 'e': e});
    _evt = _evt.isEmpty ? e : '$_evt;$e';
  }

  void go() {
    t0 = clock.ms();
    sim = st.hub.sim || st.camSim;
    _gapSub = st.hub.gapEvents.listen((g) {
      event('kopma_${g.why}_${g.dur}ms');
    });
    _tm = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
  }

  void _tick() {
    if (done) return;
    final t = el;
    if (st.camSim) _simPose(t);
    final tr = st.trk;
    final now = clock.ms();
    final vis = tr.seenAt != null && now - tr.seenAt! <= 500;
    // İşaretçi > 1 s (c.lostS) kaybolursa olay logla (ŞART §7.3).
    final lostNow = tr.seenAt != null && tr.lost(now);
    if (lostNow && !_lostTrk) event('izleme_kaybi');
    _lostTrk = lostNow;
    final tl = st.hub.last;
    final s = Smp(
      t: t,
      p: vis ? tr.pos : null,
      yaw: vis ? tr.yaw : null,
      mv: tr.mv,
      dir: tr.dir,
      telOk: st.hub.fresh,
      chg: tl?.chg ?? false,
      tilt: tl?.tilt ?? 0,
      bat: tl?.bat,
      box: st.camSim
          ? const P(0, 0)
          : (vis && st.boxSeen ? st.boxOff : null),
      camOk: !st.cam.opening,
      shook: !st.camSim && st.phoneMoved,
    );
    if (s.p != null && (st.trail.isEmpty || (st.trail.last - s.p!).len > 1)) {
      st.trail.add(s.p!);
    }
    final auto = j.feed(s);
    w.row(s, j.net, _evt);
    _evt = '';
    if (auto) {
      end('auto');
    } else if (t >= j.timeout * 1000) {
      end('timeout');
    }
    st.poke();
  }

  /// Kamera simülasyonu: göreve uygun sahte robot hareketi.
  void _simPose(int t) {
    final s = t / 1000;
    P p;
    double y = 90;
    switch (task) {
      case Task.stat:
        p = P(100 + sin(s * 3) * 0.8, 50);
      case Task.yon:
        final d = s < 3 ? 0.0 : min(100.0, (s - 3) * 25);
        p = P(100, 20 + d + sin(s * 3) * 0.5);
      case Task.sarj:
        final d = s < 3 ? 0.0 : min(30.0, (s - 3) * 10);
        p = P(100, 20 + d);
        if (d >= 30 && st.hub.src is SimTel) (st.hub.src as SimTel).chg = true;
      case Task.but:
        // bekle, ~1 m git, hedefte dur, istasyona (100,50) dön ve şarj ol
        final c1 = c.waitStart + 1; // kalkış
        final c2 = c1 + 4 + c.waitGoal + 2; // dönüş başlangıcı
        final d = s < c1
            ? 0.0
            : s < c2
                ? min(100.0, (s - c1) * 25)
                : max(0.0, 100 - (s - c2) * 25);
        p = P(100, 50 + d);
        if (s > c2 + 4.5 && st.hub.src is SimTel) (st.hub.src as SimTel).chg = true;
    }
    st.trk.feed(clock.ms(), p, y);
  }

  Future<void> end(String how) async {
    if (done) return;
    done = true;
    _tm?.cancel();
    await _gapSub?.cancel();
    String? video;
    try {
      await opened;
      video = await st.cam.stopRec();
    } catch (_) {}
    if (st.hub.src is SimTel) (st.hub.src as SimTel).chg = false;
    final r = j.finish(how);
    final res = <String, dynamic>{
      'schema': 1,
      'id': w.id,
      'task': task.name,
      'task_ad': taskTr[task],
      'sim': sim,
      'src': st.camSim ? 'sim_kamera' : 'canli',
      'approx': !st.camSim && st.floor?.approx == true,
      't0_utc': wall0.toIso8601String(),
      't1_utc': DateTime.now().toUtc().toIso8601String(),
      'dur_s': r.m['sure_s'],
      'end': how,
      'verdict': r.pass ? 'gecti' : 'kaldi',
      'why': r.why,
      'crit': r.crit.map((x) => x.toJson()).toList(),
      'metrics': r.m,
      'tel': {
        'n': st.hub.n,
        'hz': st.hub.hz,
        'bad': st.hub.bad,
        'lost': st.hub.lost,
        'gaps': st.hub.gaps.where((g) => g.to >= t0).map((g) => g.toJson()).toList(),
      },
      'events': events,
      'cfg': c.toJson(),
      'cfg_hash': c.hash(),
      'calib': {'floor': st.camSim ? null : st.floor?.toJson(), 'dock': st.dock?.toJson()},
      'device': {'os': Platform.operatingSystem, 'osv': Platform.operatingSystemVersion},
      'app': '0.1.0',
      if (st.o5?.ids.contains(w.id) == true) 'o5': {'sid': st.o5!.sid, 'no': st.o5!.ids.indexOf(w.id) + 1},
    };
    try {
      await w.seal(res, videoPath: video);
    } catch (e) {
      // mühürlenemeyen sonuç kanıt sayılmaz
      res['verdict'] = 'kaldi';
      res['why'] = 'Kayıt mühürlenemedi: $e';
    } finally {
      st.lastRes = res;
      st.trk = Trk(st.cfg);
      st.run = null;
      st.poke();
    }
  }
}
