import 'dart:math';

import '../ble/tel.dart';
import '../cfg.dart';
import 'hom.dart';

/// Hareket durumu (ŞART §5.2'deki dört durum + düştü).
enum Mv { still, move, turn, recover, fall }

/// Yön bilgisi (ŞART §5.2).
enum Dir { none, fwd, back, left, right }

String mvTr(Mv m) => const {
      Mv.still: 'Statik denge',
      Mv.move: 'Hareket ediyor',
      Mv.turn: 'Dönüyor',
      Mv.recover: 'Toparlanma',
      Mv.fall: 'Düştü',
    }[m]!;

String dirTr(Dir d) => const {
      Dir.none: '—',
      Dir.fwd: 'İleri',
      Dir.back: 'Geri',
      Dir.left: 'Sol',
      Dir.right: 'Sağ',
    }[d]!;

class _S {
  final int t;
  final P p;
  final double yaw;
  _S(this.t, this.p, this.yaw);
}

/// Kare kare robot konumunu alır; titreşimi bastırıp hareket durumu ve
/// yönü çıkarır. Saf Dart, platformdan bağımsız, birim test edilebilir.
class Trk {
  final Cfg c;
  Trk(this.c);

  final _h = <_S>[];
  P? pos; // süzgeçli konum (cm)
  double? yaw; // süzgeçli yön (°)
  int? seenAt;
  int frames = 0, seen = 0;

  double spd = 0, om = 0, fwd = 0; // pencere ölçümleri

  Mv _mot = Mv.still; // yalnızca kamera hareketi
  Mv mv = Mv.still; // nihai durum
  Dir dir = Dir.none, lastDir = Dir.none;
  bool fell = false;
  bool _rec = false;
  int? _candAt;
  Mv? _cand;
  int? _recCalmAt;
  Tel? _tel;

  bool lost(int t) => seenAt == null || t - seenAt! > c.lostS * 1000;
  double get vis => frames == 0 ? 0 : seen / frames;

  void tel(Tel t) => _tel = t;

  /// [p] ve [y] null ise işaretçi bu karede görünmedi.
  void feed(int t, P? p, double? y) {
    frames++;
    if (p != null && y != null) {
      seen++;
      seenAt = t;
      if (pos == null) {
        pos = p;
        yaw = y;
      } else {
        const a = 0.5;
        pos = pos! * (1 - a) + p * a;
        yaw = wrap(yaw! + a * wrap(y - yaw!));
      }
      _h.add(_S(t, pos!, yaw!));
      _h.removeWhere((s) => t - s.t > 3000);
      _window(t);
    }
    _classify(t);
  }

  void _window(int t) {
    final w = (c.win * 1000).round();
    _S? old;
    for (final s in _h) {
      if (t - s.t <= w) {
        old = s;
        break;
      }
    }
    final now = _h.last;
    if (old == null || now.t - old.t < 150) return;
    final dt = (now.t - old.t) / 1000;
    final d = now.p - old.p;
    spd = d.len / dt;
    om = wrap(now.yaw - old.yaw) / dt;
    final r = now.yaw * pi / 180;
    fwd = d.dot(P(cos(r), sin(r))) / dt;
  }

  void _classify(int t) {
    // --- Eğime bağlı durumlar (telemetri tazeyse) ---
    final tl = _tel;
    final fresh = tl != null && t - tl.at < c.gapS * 1000;
    if (fresh) {
      if (tl.tmax >= c.fallTilt || tl.mode == 'fault') fell = true;
      if (tl.tmax >= c.recOn || tl.mode == 'recover') {
        _rec = true;
        _recCalmAt = null;
      } else if (_rec && tl.tmax <= c.recOff) {
        _recCalmAt ??= t;
        if (t - _recCalmAt! >= 1000) _rec = false;
      }
    }

    // --- Kamera hareketi (histerezis + bekleme) ---
    if (!lost(t)) {
      Mv want = _mot;
      switch (_mot) {
        case Mv.move:
          if (spd <= c.spdOff) want = Mv.still;
          if (om.abs() >= c.omOn) want = Mv.turn;
        case Mv.turn:
          if (om.abs() <= c.omOff) {
            want = spd >= c.spdOn ? Mv.move : Mv.still;
          }
        default:
          if (om.abs() >= c.omOn) {
            want = Mv.turn;
          } else if (spd >= c.spdOn) {
            want = Mv.move;
          }
      }
      if (want != _mot) {
        if (_cand != want) {
          _cand = want;
          _candAt = t;
        }
        final hold = (want == Mv.still || _mot != Mv.still) ? c.holdOff : c.holdOn;
        if (t - _candAt! >= hold * 1000) {
          _mot = want;
          _cand = null;
        }
      } else {
        _cand = null;
      }
    }

    mv = fell
        ? Mv.fall
        : _rec
            ? Mv.recover
            : _mot;

    // --- Yön ---
    if (_mot == Mv.move && spd > 0) {
      dir = fwd.abs() >= 0.7 * spd ? (fwd > 0 ? Dir.fwd : Dir.back) : Dir.none;
    } else if (_mot == Mv.turn) {
      dir = om > 0 ? Dir.left : Dir.right; // yukarıdan bakışta saat yönü = sağ
    } else {
      dir = Dir.none;
    }
    // dururken kalan titreşim son yönü değiştirmesin
    if (dir != Dir.none && (_mot == Mv.turn || spd >= c.spdOn)) lastDir = dir;
  }
}
