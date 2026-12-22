import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../clock.dart';

/// Tek telemetri paketi.
class Tel {
  final int? bat; // %; robot göndermiyorsa null
  final double? v; // V
  final bool? chg; // donanım CHG sinyali; yoksa null
  final double tilt; // °
  final double tmax; // son 1 s en büyük |eğim| (yoksa |tilt|)
  final String mode; // idle / balance / recover / fault
  final int seq;
  final int at; // alım zamanı (monotonik ms)

  const Tel({
    this.bat,
    this.v,
    this.chg,
    required this.tilt,
    required this.tmax,
    required this.mode,
    required this.seq,
    required this.at,
  });

  /// Bozuk veya eksik pakette null döner (uygulama çökmez).
  static Tel? parse(String s, int at) {
    try {
      final j = jsonDecode(s);
      if (j is! Map) return null;
      final bat = j['bat'], chg = j['chg'], tilt = j['tilt'], seq = j['seq'];
      // bat ve chg isteğe bağlı, ama gelirse doğru tipte olmalı
      if ((bat != null && bat is! num) ||
          (chg != null && chg is! bool) ||
          tilt is! num ||
          seq is! num) {
        return null;
      }
      final tm = j['tmax'];
      return Tel(
        bat: (bat as num?)?.round().clamp(0, 100),
        v: (j['v'] as num?)?.toDouble(),
        chg: chg as bool?,
        tilt: tilt.toDouble(),
        tmax: tm is num ? tm.toDouble().abs() : tilt.toDouble().abs(),
        mode: j['mode'] is String ? j['mode'] as String : '',
        seq: seq.toInt(),
        at: at,
      );
    } catch (_) {
      return null;
    }
  }
}

enum Conn { off, scan, connecting, on, retry, err }

String connTr(Conn c) => const {
      Conn.off: 'Bağlı değil',
      Conn.scan: 'Taranıyor',
      Conn.connecting: 'Bağlanıyor',
      Conn.on: 'Bağlı',
      Conn.retry: 'Yeniden bağlanıyor',
      Conn.err: 'Hata',
    }[c]!;

/// Telemetri kaynağı: gerçek BLE (BleTel) veya simülasyon (SimTel).
abstract class TelSrc {
  bool get sim;
  /// Ham JSON metni ve alım zamanı.
  Stream<String> get raw;
  Stream<Conn> get conn;
  Future<void> stop();
}

/// Bir bağlantı kopması kaydı.
class Gap {
  final int from, to; // ms
  final String why; // 'bosluk' | 'kesilme'
  Gap(this.from, this.to, this.why);
  int get dur => to - from;
  Map<String, dynamic> toJson() => {'from': from, 'to': to, 'why': why};
}

/// Telemetriyi toplar; Hz, kopma, bozuk/kayıp paket sayar.
class Hub extends ChangeNotifier {
  TelSrc? src;
  Tel? last;
  Conn conn = Conn.off;
  int bad = 0, lost = 0, n = 0;
  final gaps = <Gap>[];
  final _times = <int>[];
  int? _downAt; // kesilme başlangıcı
  double gapS = 2.0;
  Timer? _tick;
  StreamSubscription? _a, _b;
  final _out = StreamController<Tel>.broadcast();
  final _gapOut = StreamController<Gap>.broadcast();

  Stream<Tel> get data => _out.stream;
  Stream<Gap> get gapEvents => _gapOut.stream;
  bool get sim => src?.sim ?? false;

  /// Son 10 s'deki ölçülen telemetri hızı.
  double get hz {
    final now = clock.ms();
    final t = _times.where((x) => now - x <= 10000).toList();
    if (t.length < 2) return 0;
    return (t.length - 1) * 1000 / (t.last - t.first);
  }

  /// Son paketin yaşı (ms).
  int get age => last == null ? 1 << 30 : clock.ms() - last!.at;
  bool get fresh => age < gapS * 1000;

  Future<void> use(TelSrc s) async {
    await drop();
    src = s;
    _a = s.raw.listen(_onRaw);
    _b = s.conn.listen((c) {
      final was = conn;
      conn = c;
      final now = clock.ms();
      if (was == Conn.on && c != Conn.on) _downAt ??= now;
      if (c == Conn.on && _downAt != null) {
        _addGap(Gap(_downAt!, now, 'kesilme'));
        _downAt = null;
      }
      notifyListeners();
    });
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) => notifyListeners());
  }

  void _onRaw(String s) {
    final now = clock.ms();
    final t = Tel.parse(s, now);
    if (t == null) {
      bad++;
      notifyListeners();
      return;
    }
    if (last != null) {
      final d = t.seq - last!.seq;
      if (d > 1) lost += d - 1;
      final dt = now - last!.at;
      if (dt > gapS * 1000 && _downAt == null) {
        _addGap(Gap(last!.at, now, 'bosluk'));
      }
    }
    last = t;
    n++;
    _times.add(now);
    _times.removeWhere((x) => now - x > 10000);
    _out.add(t);
    notifyListeners();
  }

  void _addGap(Gap g) {
    gaps.add(g);
    if (gaps.length > 200) gaps.removeAt(0);
    _gapOut.add(g);
  }

  Future<void> drop() async {
    await _a?.cancel();
    await _b?.cancel();
    _tick?.cancel();
    await src?.stop();
    src = null;
    last = null;
    conn = Conn.off;
    bad = lost = n = 0;
    _times.clear();
    _downAt = null;
    notifyListeners();
  }
}
