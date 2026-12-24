import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:cdtp_eval/core/ble/tel.dart';
import 'package:cdtp_eval/core/ble/wifi_tel.dart';
import 'package:cdtp_eval/core/cfg.dart';
import 'package:cdtp_eval/core/clock.dart';
import 'package:cdtp_eval/core/geo/hom.dart';
import 'package:cdtp_eval/core/geo/trk.dart';
import 'package:cdtp_eval/core/judge/judge.dart';
import 'package:cdtp_eval/core/rec/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

/// Testte kontrol edilebilir sahte telemetri kaynağı (yalnızca raw akışı).
class _FakeSrc implements TelSrc {
  final _raw = StreamController<String>.broadcast();
  final _conn = StreamController<Conn>.broadcast();
  @override
  bool get sim => true;
  @override
  Stream<String> get raw => _raw.stream;
  @override
  Stream<Conn> get conn => _conn.stream;
  void emit(String s) => _raw.add(s);
  @override
  Future<void> stop() async {}
}

Smp smp(int t, P? p, {double yaw = 90, Mv mv = Mv.still, Dir dir = Dir.none,
        bool chg = false, double tilt = 0, bool telOk = true, P? box}) =>
    Smp(t: t, p: p, yaw: yaw, mv: mv, dir: dir, telOk: telOk, chg: chg, tilt: tilt, bat: 80, box: box);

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

  group('Yedek mod ve bindirme', () {
    test('Robot gezdirilince mesafe %3 içinde, toPx ters dönüşüm', () {
      const fw = 1280.0, fh = 720.0, ht = 135.0;
      final f0 = 0.78 * fw, th = 30 * pi / 180; // gerçek odak varsayımdan farklı
      P px(P w) {
        final y = w.y + ht * tan(th);
        final zc = y * sin(th) + ht * cos(th), yc = -(y * cos(th) - ht * sin(th));
        return P(fw / 2 + f0 * w.x / zc, fh / 2 + f0 * yc / zc);
      }

      List<P> mk(P c) => [
            for (final q in const [P(-4, 4), P(4, 4), P(4, -4), P(-4, -4)]) px(c + q)
          ];
      final ms = [
        for (var i = 0; i < 60; i++)
          mk(i < 30 ? P(-45.0 + 3 * i, -20) : P(45, -20 + (i - 30) * 2.0))
      ];
      final f = Floor.fromMarks(ms, fw, fh, 8, 0.75)!;
      expect(f.approx, isTrue);
      final (a, y) = f.robot(mk(const P(-50, 0)));
      final (b, _) = f.robot(mk(const P(50, 0)));
      expect((b - a).len, closeTo(100, 3));
      expect(y.abs(), lessThan(3)); // eksen ilk işaretçiyle aynı yönde
      expect((f.toPx(b) - center(mk(const P(50, 0)))).len, lessThan(1e-6));
      expect(Floor.fromMarks(ms.sublist(0, 5), fw, fh, 8, 0.75), isNull);
      expect(Floor.fromJson(f.toJson()).approx, isTrue);
    });

    test('turn: 90° saat yönü', () {
      final p = turn(const P(10, 20), 1280, 720, 90);
      expect((p.x, p.y), (700, 10));
      expect(turn(p, 720, 1280, 270).x, 10);
    });
  });

  group('Kutu', () {
    Res go(P? Function(int t) box) {
      final j = Judge(Task.stat, Cfg());
      var end = false;
      for (var t = 0; !end; t += 100) {
        end = j.feed(smp(t, const P(100, 50), box: box(t)));
      }
      return j.finish('auto');
    }

    test('Yerinde duran kutu geçer', () {
      final r = go((t) => P(2 + (t % 200) / 200, 1));
      expect(r.pass, isTrue);
      expect(r.crit.any((c) => c.key == 'kutu'), isTrue);
    });
    test('Kayan veya görünmez olan kutu kalır', () {
      expect(go((t) => t < 10000 ? P.zero : const P(20, 0)).pass, isFalse);
      expect(go((t) => t < 10000 ? P.zero : null).pass, isFalse);
    });
    test('Kısa görünmezlik ve tek hatalı kare kutuyu düşürmez', () {
      expect(go((t) => t > 9000 && t < 11000 ? null : P.zero).pass, isTrue);
      expect(go((t) => t == 9000 ? const P(30, 0) : P.zero).pass, isTrue);
    });
    test('Test biterken düşen kutu kalır', () {
      expect(go((t) => t < 29000 ? P.zero : null).pass, isFalse);
    });
    test('Yükseklik farkı: duran kutu dönüş ve ilerlemede kaymış görünmez', () {
      const fw = 1280.0, fh = 720.0, ht = 135.0, zr = 15.0, zb = 20.0;
      const f0 = 0.75 * fw, th = 25 * pi / 180;
      P px(P w, double z) {
        final y = w.y - 60 + (ht) * tan(th), d = ht - z;
        final zc = y * sin(th) + d * cos(th), yc = -(y * cos(th) - d * sin(th));
        return P(fw / 2 + f0 * (w.x - 75) / zc, fh / 2 + f0 * yc / zc);
      }

      final f = Floor.fromCenters({
        1: px(P.zero, 0), 2: px(const P(150, 0), 0),
        3: px(const P(0, 120), 0), 4: px(const P(150, 120), 0),
      }, 150, 120)
        ..k = 1 - zr / ht;
      final cam = f.camera(fw, fh, 0.75);
      expect(cam.$2, closeTo(ht, 1));
      expect(f.kFor(zr, fw, fh, 0.75), closeTo(1 - zr / ht, 0.002));
      expect(f.kFor(zr, fw, fh, 0.68), closeTo(1 - zr / ht, 0.015)); // odak farklı telefon
      P off(P r, double yaw, double dh) {
        final a = yaw * pi / 180;
        final b = r + P(cos(a), sin(a)) * -9;
        return f.box(px(b, zb), px(r, zr), yaw, dh, cam);
      }

      final o = off(const P(40, 10), 90, zb - zr);
      expect((o - const P(-9, 0)).len, lessThan(0.5));
      expect((off(const P(40, 110), 90, zb - zr) - o).len, lessThan(0.5));
      expect((off(const P(110, 60), -90, zb - zr) - o).len, lessThan(0.5));
      expect((off(const P(110, 60), -90, 0) - off(const P(40, 10), 90, 0)).len, greaterThan(2));
    });
    test('Başta görünüp testte hiç görünmeyen kutu kalır', () {
      final j = Judge(Task.stat, Cfg(), boxOn: true);
      for (var t = 0; t <= 30000; t += 100) {
        j.feed(smp(t, const P(100, 50)));
      }
      expect(j.finish('auto').pass, isFalse);
    });
    test('Kayıt açılırken gecikmeli ilk kare: kutu yine izlenir, görünürlük bozulmaz', () {
      final j = Judge(Task.stat, Cfg());
      for (var t = 0; t <= 30000; t += 100) {
        final on = t >= 3900;
        j.feed(Smp(t: t, p: on ? const P(100, 50) : null, yaw: 90, mv: Mv.still, dir: Dir.none,
            telOk: true, chg: false, tilt: 0, box: on ? P.zero : null, camOk: on));
      }
      final r = j.finish('auto');
      expect(r.pass, isTrue, reason: r.why);
      expect(r.crit.any((c) => c.key == 'kutu'), isTrue);
    });
    test('Kutu işaretçisi yoksa ölçüt eklenmez', () {
      final r = go((_) => null);
      expect(r.pass, isTrue);
      expect(r.crit.any((c) => c.key == 'kutu'), isFalse);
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
    test('bat ve chg olmadan da paket geçerli', () {
      final t = Tel.parse('{"tilt":1,"seq":1}', 0)!;
      expect(t.bat, isNull);
      expect(t.chg, isNull);
    });
    test('Wi-Fi durum çevirisi', () {
      String m(Map d) => WifiTel.pack(d, 0, 1)['mode'];
      expect(m({'armed': false}), 'idle');
      expect(m({'armed': true, 'fault': 'none'}), 'balance');
      expect(m({'armed': true, 'balancePriority': true}), 'recover');
      expect(m({'armed': true, 'fault': 'x'}), 'fault');
      final p = WifiTel.pack({'pitch': 1, 'bat': 72, 'batV': 11.7, 'chg': true}, 1, 1);
      expect([p['bat'], p['v'], p['chg']], [72, 11.7, true]);
      expect(WifiTel.pack({'pitch': 1}, 1, 1).containsKey('chg'), isFalse);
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

    test('Telemetri erken koparsa statik denge kalır', () {
      final j = Judge(Task.stat, Cfg());
      var end = false;
      for (var t = 0; !end; t += 100) {
        end = j.feed(smp(t, const P(100, 50), telOk: t < 3000));
      }
      expect(j.finish('auto').pass, isFalse);
    });

    test('Birkaç saniyelik kopma statik dengeyi geçirmez', () {
      final j = Judge(Task.stat, Cfg());
      var end = false;
      for (var t = 0; !end; t += 100) {
        end = j.feed(smp(t, const P(100, 50), telOk: t < 10000 || t >= 12000));
      }
      expect(j.finish('auto').pass, isFalse);
    });

    test('Kayıt açılırken kaçan ilk hareket mesafeden düşmez', () {
      final j = Judge(Task.yon, Cfg(), p0: const P(50, 10), yaw0: 90);
      var end = false;
      for (var t = 100; !end && t < 20000; t += 100) {
        final double y = 10.0 + min<double>(100, max<double>(0, (t - 300) * 0.025));
        final go = y < 110;
        end = j.feed(Smp(t: t, p: t < 1500 ? null : P(50, y), yaw: 90,
            mv: go ? Mv.move : Mv.still, dir: go ? Dir.fwd : Dir.none,
            telOk: true, chg: false, tilt: 0, camOk: t >= 1500));
      }
      final r = j.finish('auto');
      expect(r.pass, isTrue, reason: r.why);
      expect(r.m['net_cm'], closeTo(100, 0.1));
    });

    test('Telefon kımıldarsa geçmez', () {
      final j = Judge(Task.stat, Cfg());
      for (var t = 0; t <= 30000; t += 100) {
        j.feed(Smp(t: t, p: const P(50, 50), yaw: 90, mv: Mv.still, dir: Dir.none,
            telOk: true, chg: false, tilt: 0, shook: t == 5000));
      }
      expect(j.finish('auto').pass, isFalse);
    });

    test('Şarj: temassız ilk denemeden sonra yeniden yerleşme sayılır, titreşim sayılmaz', () {
      final d = Dock(const P(100, 100), 90, 0);
      Res go(int out) {
        final j = Judge(Task.sarj, Cfg(), dock: d);
        for (var t = 0; t < 30000; t += 100) {
          final away = t < 1000 || (t >= 8000 && t < 8000 + out);
          if (j.feed(smp(t, away ? const P(100, 60) : const P(100, 100), chg: t >= 12000))) break;
        }
        return j.finish('auto');
      }

      expect(go(2000).pass, isTrue); // 10. s'de yeniden yerleşti, 12. s'de şarj
      expect(go(300).pass, isFalse); // anlık sıçrama: ilk yerleşmeden 11 s sonra şarj
    });

    test('Kısa CHG darbesi şarj testini geçirmez', () {
      final d = Dock(const P(100, 100), 90, 0);
      final j = Judge(Task.sarj, Cfg(), dock: d);
      for (var t = 0; t < 20000; t += 100) {
        j.feed(smp(t, t < 1000 ? const P(100, 60) : const P(100, 100),
            chg: t >= 500 && t < 700));
      }
      expect(j.finish('timeout').pass, isFalse);
      expect(j.finish('manual').pass, isFalse);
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

  group('Hub (bağlantı kopması, kayıp paket)', () {
    late FakeClock fake;
    late Hub hub;
    late _FakeSrc src;

    setUp(() async {
      fake = FakeClock();
      clock = fake;
      hub = Hub();
      src = _FakeSrc();
      await hub.use(src);
    });

    tearDown(() async {
      await hub.drop();
      clock = SysClock();
    });

    Future<void> send(int t, String json) async {
      fake.t = t;
      src.emit(json);
      await Future.delayed(Duration.zero);
    }

    test('1,9 s boşluk kopma sayılmaz', () async {
      await send(0, '{"bat":80,"chg":false,"tilt":0,"seq":1}');
      await send(1900, '{"bat":80,"chg":false,"tilt":0,"seq":2}');
      expect(hub.gaps, isEmpty);
    });

    test('2,1 s boşluk kopma sayılır', () async {
      await send(0, '{"bat":80,"chg":false,"tilt":0,"seq":1}');
      await send(2100, '{"bat":80,"chg":false,"tilt":0,"seq":2}');
      expect(hub.gaps.length, 1);
      expect(hub.gaps.first.why, 'bosluk');
    });

    test('seq atlaması kayıp paket sayılır', () async {
      await send(0, '{"bat":80,"chg":false,"tilt":0,"seq":1}');
      await send(100, '{"bat":80,"chg":false,"tilt":0,"seq":5}');
      expect(hub.lost, 3); // 2,3,4 kayıp
    });

    test('bozuk JSON çökmez, sayılır; iyi paket akışı bozulmaz', () async {
      await send(0, '{"bat":80,"chg":false,"tilt":0,"seq":1}');
      await send(100, '{"foo":1}');
      await send(200, '{"bat":81,"chg":false,"tilt":0,"seq":2}');
      expect(hub.bad, 1);
      expect(hub.n, 2);
      expect(hub.last!.seq, 2);
    });
  });

  group('Yeniden değerlendirme ve mimari', () {
    test('Aynı logdan yeniden değerlendirme aynı sonucu verir', () {
      // Aynı örnek dizisini iki ayrı Judge'a besle; hüküm ve ölçütler birebir aynı olmalı.
      List<Smp> senaryo() {
        final out = <Smp>[];
        var t = 0;
        for (; t < 3000; t += 100) {
          out.add(smp(t, const P(100, 20)));
        }
        for (var y = 0.0; y <= 100; y += 2.5) {
          t += 100;
          out.add(smp(t, P(100, 20 + y), mv: Mv.move, dir: Dir.fwd));
        }
        for (var k = 0; k < 40; k++) {
          t += 100;
          out.add(smp(t, const P(100, 120)));
        }
        return out;
      }

      Res evalAll(List<Smp> log) {
        final j = Judge(Task.yon, Cfg(), want: Dir.fwd);
        var end = false;
        for (final s in log) {
          if (!end) end = j.feed(s);
        }
        return j.finish(end ? 'auto' : 'manual');
      }

      final log = senaryo();
      final r1 = evalAll(log);
      final r2 = evalAll(log);
      expect(r2.pass, r1.pass);
      expect(r2.why, r1.why);
      expect(r2.m['net_cm'], r1.m['net_cm']);
      expect(r2.crit.map((c) => c.toJson().toString()).toList(),
          r1.crit.map((c) => c.toJson().toString()).toList());
    });

    test('UI katmanı hükmü/kaydı doğrudan değiştiremez (statik tarama)', () {
      // §9 [ŞART]: "Hükmü değiştiren ... hiçbir ekran ya da fonksiyon yoktur."
      // lib/ui/*.dart hiçbir dosyada RecWrite açmaz, .seal() çağırmaz ve
      // Judge/Res nesnesini kendi oluşturmaz (yalnızca salt okunur RecRead/Recs kullanır).
      final dir = Directory('lib/ui');
      expect(dir.existsSync(), isTrue, reason: 'lib/ui bulunamadı; testi proje kökünden çalıştırın');
      final yasakli = RegExp(r'RecWrite\s*\.|\.seal\s*\(|Judge\s*\(');
      for (final f in dir.listSync(recursive: true).whereType<File>()) {
        if (!f.path.endsWith('.dart')) continue;
        final s = f.readAsStringSync();
        final m = yasakli.firstMatch(s);
        expect(m, isNull,
            reason: '${f.path} hükmü/kaydı doğrudan değiştirebilecek bir çağrı içeriyor: '
                '${m?.group(0)}');
      }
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
      expect(await lg.check(Directory('${dir.path}/recs')), {'a': null});

      f.writeAsStringSync('t,x\n0,2\n');
      expect((await lg.check(Directory('${dir.path}/recs')))['a'], isNotNull);
      expect(await lg.verify(recs: Directory('${dir.path}/recs')), isNotNull);

      f.writeAsStringSync('t,x\n0,1\n');
      final add = File('${rec.path}/video.mp4')..writeAsStringSync('x');
      expect(await lg.verify(recs: Directory('${dir.path}/recs')), isNotNull);
      add.deleteSync();
      final extra = Directory('${dir.path}/recs/b')..createSync();
      File('${extra.path}/result.json').writeAsStringSync('{}');
      expect(await lg.verify(recs: Directory('${dir.path}/recs')), isNotNull);
      extra.deleteSync(recursive: true);
      final lines = File('${dir.path}/ledger.jsonl').readAsLinesSync();
      lines[0] = lines[0].replaceFirst('"test"', '"tset"');
      File('${dir.path}/ledger.jsonl').writeAsStringSync('${lines.join('\n')}\n');
      expect(await lg.verify(), isNotNull);
    });

    test('Yarım kalan son satır kilitlemez; eşzamanlı yazma zinciri bozmaz', () async {
      final dir = await Directory.systemTemp.createTemp('cdtp');
      final f = File('${dir.path}/ledger.jsonl');
      final lg = Ledger(f);
      await lg.add('note', 'a', {});
      f.writeAsStringSync('{"n":1,"ts":"20', mode: FileMode.append);
      await Future.wait([for (var i = 0; i < 20; i++) Ledger(f).add('note', '$i', {})]);
      expect(await lg.verify(), isNull);
      expect((await lg.read()).length, 21);
    });
  });
}
