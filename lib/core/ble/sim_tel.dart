import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'tel.dart';

enum Scn { normal, dock, drop, wobble, fall, bad }

String scnTr(Scn s) => const {
      Scn.normal: 'Normal denge',
      Scn.dock: 'Şarja yerleşme (20. s)',
      Scn.drop: '2,5 s bağlantı kopması (10. s)',
      Scn.wobble: 'Sallanıp toparlanma',
      Scn.fall: 'Düşme (15. s)',
      Scn.bad: 'Bozuk paketler',
    }[s]!;

/// Sahte telemetri: gerçek BLE ile aynı arayüz, robot olmadan geliştirme.
/// Ayrıca elle kontrol: [chg] ve [kick] ile masada deneme yapılabilir.
class SimTel implements TelSrc {
  Scn scn;
  bool chg = false; // elle şarj anahtarı
  double _kick = 0; // elle sallama
  final _raw = StreamController<String>.broadcast();
  final _conn = StreamController<Conn>.broadcast();
  Timer? _t;
  int _seq = 0, _s = 0;
  double _bat = 92;
  final _rnd = Random(7);

  SimTel([this.scn = Scn.normal]) {
    scheduleMicrotask(() => _conn.add(Conn.connecting));
    Future.delayed(const Duration(milliseconds: 600), () {
      _conn.add(Conn.on);
      _t = Timer.periodic(const Duration(seconds: 1), (_) => _step());
    });
  }

  @override
  bool get sim => true;
  @override
  Stream<String> get raw => _raw.stream;
  @override
  Stream<Conn> get conn => _conn.stream;

  void kick() => _kick = 9;

  void _step() {
    _s++;
    // 2,5 s kopma: 10–12. saniyelerde paket gönderme
    if (scn == Scn.drop && _s >= 10 && _s <= 12) {
      if (_s == 10) _conn.add(Conn.retry);
      return;
    }
    if (scn == Scn.drop && _s == 13) _conn.add(Conn.on);
    if (scn == Scn.bad && _s % 4 == 0) {
      _raw.add(_s % 8 == 0 ? '{"bat":' : '{"foo":1}');
      return;
    }
    var on = chg || (scn == Scn.dock && _s >= 20);
    _bat = on ? min(100, _bat + 0.2) : max(0, _bat - 0.05);
    var tilt = (_rnd.nextDouble() - 0.5) * 2.4 + _kick * cos(_s.toDouble());
    var tmax = tilt.abs() + _rnd.nextDouble() * 0.8 + _kick;
    var mode = 'balance';
    if (scn == Scn.wobble && _s % 12 >= 6 && _s % 12 <= 7) {
      tilt = 8 * (_s.isEven ? 1 : -1);
      tmax = 9.5;
      mode = 'recover';
    }
    if (scn == Scn.fall && _s >= 15) {
      tilt = 80;
      tmax = 85;
      mode = 'fault';
    }
    if (_kick > 0) _kick = max(0, _kick - 3);
    if (_kick > 6) mode = 'recover';
    _seq++;
    final v = 9.6 + 3.0 * _bat / 100;
    _raw.add(jsonEncode({
      'bat': _bat.round(),
      'v': double.parse(v.toStringAsFixed(2)),
      'chg': on,
      'tilt': double.parse(tilt.toStringAsFixed(1)),
      'tmax': double.parse(tmax.toStringAsFixed(1)),
      'mode': mode,
      'seq': _seq,
    }));
  }

  @override
  Future<void> stop() async {
    _t?.cancel();
    _conn.add(Conn.off);
  }
}
