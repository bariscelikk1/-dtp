import 'dart:io';
import 'dart:math';

import 'package:cdtp_eval/core/ble/tel.dart';
import 'package:cdtp_eval/core/cfg.dart';
import 'package:cdtp_eval/core/geo/hom.dart';
import 'package:cdtp_eval/core/geo/trk.dart';
import 'package:cdtp_eval/core/judge/judge.dart';
import 'package:cdtp_eval/core/rec/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

Smp smp(int t, P? p, {double yaw = 90, Mv mv = Mv.still, Dir dir = Dir.none,
        bool chg = false, double tilt = 0}) =>
    Smp(t: t, p: p, yaw: yaw, mv: mv, dir: dir, telOk: true, chg: chg, tilt: tilt, bat: 80);

void main() {
  group('Homografi', () {
    test('4 nokta eşlemesi kesin', () {
      final src = [const P(100, 400), const P(900, 420), const P(250, 150), const P(780, 160)];
      final dst = [const P(0, 0), const P(150, 0), const P(0, 120), const P(150, 120)];
      final h = homo(src, dst);
      for (var i = 0; i < 4; i++) {
        final q = apply(h, src[i]);
        expect((q - dst[i]).len, lessThan(1e-6));
      }
    });

    test('Köşegen kesişimi = kare merkezi', () {
      final c = center([const P(0, 0), const P(2, 0), const P(2, 2), const P(0, 2)]);
      expect(c.x, closeTo(1, 1e-9));
      expect(c.y, closeTo(1, 1e-9));
    });
  });

  group('Telemetri', () {
    test('Geçerli paket', () {
      final t = Tel.parse('{"bat":87,"v":12.1,"chg":true,"tilt":-1.8,"tmax":3.2,"mode":"balance","seq":5}', 0)!;
      expect(t.bat, 87);
      expect(t.chg, isTrue);
      expect(t.tmax, 3.2);
    });
    test('Bozuk paket null döner, çökmez', () {
      expect(Tel.parse('{"bat":', 0), isNull);
      expect(Tel.parse('{"foo":1}', 0), isNull);
    });
    test('tmax yoksa |tilt|', () {
      expect(Tel.parse('{"bat":5,"chg":false,"tilt":-4,"seq":1}', 0)!.tmax, 4);
    });
  });

  group('Takip', () {
    test('Yerinde salınan robot statik denge kalır', () {
      final tr = Trk(Cfg());
      for (var i = 0; i < 300; i++) {
        final t = i * 33;
        tr.feed(t, P(100 + sin(t / 150) * 1.5, 50), 90 + sin(t / 200) * 2);
        expect(tr.mv, Mv.still, reason: 't=$t');
      }
    });

    test('İleri hareket: Hareket ediyor + İleri', () {
      final tr = Trk(Cfg());
      for (var i = 0; i < 90; i++) {
        final t = i * 33;
        tr.feed(t, P(100, 20 + t * 0.02), 90); // 20 cm/s, yön +y
      }
      expect(tr.mv, Mv.move);
      expect(tr.dir, Dir.fwd);
    });

    test('Geri hareket: Geri', () {
      final tr = Trk(Cfg());
      for (var i = 0; i < 90; i++) {
        final t = i * 33;
        tr.feed(t, P(100, 120 - t * 0.02), 90);
      }
      expect(tr.dir, Dir.back);
    });

    test('Sağa dönüş (saat yönü) = Sağ', () {
      final tr = Trk(Cfg());
      for (var i = 0; i < 90; i++) {
        final t = i * 33;
        tr.feed(t, const P(100, 50), 90 - t * 0.06); // -60°/s
      }
      expect(tr.mv, Mv.turn);
      expect(tr.dir, Dir.right);
    });
  });

  group('Değerlendirme', () {
    Res yon(double d) {
      final j = Judge(Task.yon, Cfg(), want: Dir.fwd);
      var t = 0;
      for (; t <= 2000; t += 100) {
        j.feed(smp(t, const P(100, 20)));
      }
      for (var y = 0.0; y <= d; y += 2.5) {
        t += 100;
        j.feed(smp(t, P(100, 20 + y), mv: Mv.move, dir: Dir.fwd));
      }
      var end = false;
      for (var k = 0; k < 40 && !end; k++) {
        t += 100;
        end = j.feed(smp(t, P(100, 20 + d)));
      }
      return j.finish(end ? 'auto' : 'manual');
    }

    test('Yönlendirme sınırları', () {
      expect(yon(100).pass, isTrue);
      expect(yon(80).pass, isTrue);
      expect(yon(120).pass, isTrue);
      expect(yon(77.5).pass, isFalse);
      expect(yon(122.5).pass, isFalse);
    });

    test('Statik denge 30 s geçer, düşme kalır', () {
      final j = Judge(Task.stat, Cfg());
      var end = false;
      for (var t = 0; !end; t += 100) {
        end = j.feed(smp(t, const P(100, 50)));
      }
      expect(j.finish('auto').pass, isTrue);

      final k = Judge(Task.stat, Cfg());
      k.feed(smp(0, const P(100, 50)));
      final e = k.feed(smp(100, const P(100, 50), mv: Mv.fall));
      expect(e, isTrue);
      expect(k.finish('auto').pass, isFalse);
    });

    test('Şarj: 4,9 s geçer, 5,5 s kalır', () {
      Res run(int lagMs) {
        final d = Dock(const P(100, 100), 90, 0);
        final j = Judge(Task.sarj, Cfg(), dock: d);
        var t = 0;
        for (; t < 1000; t += 100) {
          j.feed(smp(t, const P(100, 60)));
        }
        final arr = t;
        var end = false;
        while (!end && t < 20000) {
          t += 100;
          end = j.feed(smp(t, const P(100, 100), chg: t - arr >= lagMs));
        }
        return j.finish(end ? 'auto' : 'timeout');
      }

      expect(run(4900).pass, isTrue);
      expect(run(5500).pass, isFalse);
    });

    test('Görünürlük düşükse kanıt yetersiz', () {
      final j = Judge(Task.stat, Cfg());
      var end = false;
      for (var t = 0; !end; t += 100) {
        end = j.feed(smp(t, t % 500 == 0 ? const P(100, 50) : null));
      }
      expect(j.finish('auto').pass, isFalse);
    });
  });

  group('Karma zinciri', () {
    test('Tek bayt değişikliği yakalanır', () async {
      final dir = await Directory.systemTemp.createTemp('cdtp');
      final rec = Directory('${dir.path}/recs/a')..createSync(recursive: true);
      final f = File('${rec.path}/log.csv')..writeAsStringSync('t,x\n0,1\n');
      final lg = Ledger(File('${dir.path}/ledger.jsonl'));
      await lg.add('test', 'a', {'log.csv': await fileSha(f)});
      await lg.add('note', 'a', {}, text: 'jüri notu');
      expect(await lg.verify(recs: Directory('${dir.path}/recs')), isNull);

      f.writeAsStringSync('t,x\n0,2\n');
      expect(await lg.verify(recs: Directory('${dir.path}/recs')), isNotNull);

      f.writeAsStringSync('t,x\n0,1\n');
      final lines = File('${dir.path}/ledger.jsonl').readAsLinesSync();
      lines[0] = lines[0].replaceFirst('"test"', '"tset"');
      File('${dir.path}/ledger.jsonl').writeAsStringSync('${lines.join('\n')}\n');
      expect(await lg.verify(), isNotNull);
    });
  });
}
