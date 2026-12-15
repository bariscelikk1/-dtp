// Küçük simülasyon demosu: cihaz/emülatör/derleme GEREKMEZ.
// Gerçek üretim mantığını (Trk + Judge) sahte robot hareketiyle sürer ve
// dört görevi terminalde adım adım oynatıp GEÇTİ/KALDI verir.
//
// Çalıştır:  flutter test test/sim_demo_test.dart
//
// Not: Bu bir "test" değil, görsel bir demodur; hepsi tek expect ile biter
// (motor çökmeden dört görevi de sonuçlandırabiliyor mu?).
import 'dart:io';
import 'dart:math';

import 'package:cdtp_eval/core/ble/tel.dart';
import 'package:cdtp_eval/core/cfg.dart';
import 'package:cdtp_eval/core/geo/hom.dart';
import 'package:cdtp_eval/core/geo/trk.dart';
import 'package:cdtp_eval/core/judge/judge.dart';
import 'package:flutter_test/flutter_test.dart';

/// Bir karedeki sahte robot durumu.
class Pose {
  final P p;
  final double yaw, tilt;
  final bool chg;
  Pose(this.p, {this.yaw = 90, this.tilt = 0, this.chg = false});
}

/// Bir görevi 100 ms adımlarla sürer, oyun-oyun döküm basar, Res döner.
Res oynat(String ad, Task task, Pose Function(double s) sim,
    {Dir want = Dir.fwd, Dock? dock, int maxMs = 60000}) {
  final c = Cfg();
  final trk = Trk(c);
  final j = Judge(task, c, want: want, dock: dock);
  stdout.writeln('\n══════════════════════════════════════════════');
  stdout.writeln('  GÖREV: $ad  (Modül ${taskMod[task]})');
  stdout.writeln('  Kural: ${taskRule[task]}');
  stdout.writeln('──────────────────────────────────────────────');

  var t = 0;
  var end = false;
  while (!end && t <= maxMs) {
    final s = t / 1000;
    final pose = sim(s);
    final tel = Tel(
      bat: 80, chg: pose.chg, tilt: pose.tilt, tmax: pose.tilt.abs(),
      mode: 'balance', seq: t ~/ 100, at: t,
    );
    trk.tel(tel);
    trk.feed(t, pose.p, pose.yaw);
    final smp = Smp(
      t: t, p: trk.pos, yaw: trk.yaw, mv: trk.mv, dir: trk.dir,
      telOk: true, chg: pose.chg, tilt: pose.tilt, bat: 80,
    );
    end = j.feed(smp);

    if (t % 2500 == 0 || end) {
      final pos = trk.pos == null
          ? '—'
          : '(${f1(trk.pos!.x)},${f1(trk.pos!.y)})';
      final extra = switch (task) {
        Task.yon => ' mesafe=${f1(j.dist)}cm',
        Task.sarj => ' şarj=${smp.chg ? "AÇIK" : "kapalı"}'
            '${j.arrAt != null ? " yerleşti" : ""}',
        Task.but => ' aşama=${j.stage}/4 mesafe=${f1(j.dist)}cm'
            '${smp.chg ? " şarj:AÇIK" : ""}',
        Task.stat => ' sapma=${f1(j.drift)}cm',
      };
      stdout.writeln('  t=${f1(s).padLeft(5)}s | ${mvTr(trk.mv).padRight(14)}'
          '| yön=${dirTr(trk.dir).padRight(5)} | konum=$pos$extra');
    }
    t += 100;
  }

  final how = end ? 'auto' : 'timeout';
  final r = j.finish(how);
  stdout.writeln('──────────────────────────────────────────────');
  stdout.writeln('  SONUÇ: ${r.pass ? "✅ GEÇTİ" : "❌ KALDI"}  (${r.why})');
  for (final crit in r.crit) {
    stdout.writeln('    ${crit.ok ? "✓" : "✗"} ${crit.ad}: '
        '${crit.val} (eşik ${crit.lim})');
  }
  return r;
}

void main() {
  test('Dört görev + düşme — sahte hareketle uçtan uca', () {
    // 1) STATİK DENGE: yerinde hafif salınım, 30 s → GEÇMELİ.
    final stat = oynat('Statik Denge', Task.stat,
        (s) => Pose(P(100 + sin(s * 3) * 0.8, 50)), maxMs: 35000);
    expect(stat.pass, isTrue, reason: 'Statik denge geçmeliydi');

    // 2) ROBOT YÖNLENDİRMESİ (İleri): 3 s bekle, sonra +y'de ~100 cm ilerle,
    //    dur → GEÇMELİ.
    final yon = oynat('Robot Yönlendirmesi', Task.yon, want: Dir.fwd, (s) {
      final d = s < 3 ? 0.0 : min(100.0, (s - 3) * 25);
      return Pose(P(100, 20 + d + sin(s * 3) * 0.4));
    }, maxMs: 45000);
    expect(yon.pass, isTrue, reason: 'Yönlendirme geçmeliydi');

    // 3) ŞARJ ETME: istasyona (100,120) yaklaş, yerleş, şarj başlat → GEÇMELİ.
    final dock = Dock(const P(100, 120), 90, 0);
    final sarj = oynat('Şarj Etme', Task.sarj, dock: dock, (s) {
      final d = s < 2 ? 0.0 : min(60.0, (s - 2) * 20); // 60→120
      final y = 60 + d;
      final at = y >= 119;
      return Pose(P(100, y), chg: at && s > 5);
    }, maxMs: 30000);
    expect(sarj.pass, isTrue, reason: 'Şarj geçmeliydi');

    // 4) BÜTÜNLEŞİK GÖREV: başta 5 s bekle → ~1 m ilerle → hedefte bekle →
    //    istasyona yerleş → şarj. → GEÇMELİ.
    final but = oynat('Bütünleşik Görev', Task.but, dock: dock, (s) {
      double y;
      if (s < 5) {
        y = 20; // başta bekleme
      } else if (s < 10) {
        y = 20 + min(100.0, (s - 5) * 25); // hedefe git (+100 cm → y=120)
      } else {
        y = 120; // hedefte bekle + yerleş
      }
      final at = y >= 119;
      return Pose(P(100, y), chg: at && s > 16);
    }, maxMs: 60000);
    expect(but.pass, isTrue, reason: 'Bütünleşik görev geçmeliydi');

    // 5) DÜŞME örneği: 15. s'de devrilir → KALMALI (motor düşmeyi yakalıyor mu).
    final dus = oynat('Statik Denge (DÜŞME örneği)', Task.stat, (s) {
      final tilt = s >= 15 ? 80.0 : sin(s * 3) * 1.0;
      return Pose(const P(100, 50), tilt: tilt);
    }, maxMs: 35000);
    expect(dus.pass, isFalse, reason: 'Düşme kalmalıydı');

    stdout.writeln('\n✅ Demo bitti: dört görev de çöküşsüz sonuçlandı, '
        'düşme doğru şekilde KALDI verdi.');
  });
}
