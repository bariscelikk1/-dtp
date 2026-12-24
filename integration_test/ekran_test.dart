import 'dart:convert';
import 'dart:io';

import 'package:cdtp_eval/core/ble/sim_tel.dart';
import 'package:cdtp_eval/core/geo/hom.dart';
import 'package:cdtp_eval/core/geo/trk.dart';
import 'package:cdtp_eval/core/judge/judge.dart';
import 'package:cdtp_eval/core/rec/rec.dart';
import 'package:cdtp_eval/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

// Sanal telefonun kamerası robot.mp4'ü gösterir: robot 17 s durur, 7 s'de
// 100 cm ileri gider, 20 s durur; video başa sarar.
void main() {
  final b = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final st = app.st;

  testWidgets('ekranlar', (t) async {
    Future<void> wait([int ms = 1500]) async {
      final sw = Stopwatch()..start();
      while (sw.elapsedMilliseconds < ms) {
        await t.pump(const Duration(milliseconds: 120));
      }
    }

    Future<bool> till(bool Function() ok, [int s = 60]) async {
      final sw = Stopwatch()..start();
      while (!ok() && sw.elapsed.inSeconds < s) {
        await t.pump(const Duration(milliseconds: 120));
      }
      return ok();
    }

    Future<void> shot(String n) async {
      await wait(600);
      await b.takeScreenshot(n);
    }

    Future<void> tap(String s) async {
      final f = find.text(s);
      if (f.evaluate().isEmpty) {
        await t.drag(find.byType(Scrollable).first, const Offset(0, 3000));
        await wait(500);
      }
      if (f.evaluate().isEmpty) {
        await t.scrollUntilVisible(f, 250, scrollable: find.byType(Scrollable).first);
      }
      await t.ensureVisible(f.first);
      await wait(400);
      await t.tap(f.first);
      await wait(1000);
    }

    Future<void> back() async {
      await t.pageBack();
      await wait(1000);
    }

    app.main();
    final old = FlutterError.onError;
    FlutterError.onError = (d) {
      debugPrint('SONUC HATA ${d.exception.runtimeType} ${d.exception}');
      debugPrint('${d.stack}');
      old?.call(d);
    };
    addTearDown(() => FlutterError.onError = old);
    try {
    await wait(6000);
    await b.convertFlutterSurfaceToImage();
    await shot('01_ana');

    // ---------- gerçek kamera yolu ----------
    await st.useSim(Scn.normal); // yalnız telemetri sahte
    final all = await till(() => st.seenIds.containsAll([0, 1, 2, 3, 4, 6]));
    debugPrint('SONUC gorulen=${st.seenIds} fps=${st.fps} kare=${st.fw}x${st.fh} '
        'sensor=${st.cam.ctl?.description.sensorOrientation} err=${st.camErr}');
    for (var i = 0; i < 6; i++) {
      await wait(1000);
      debugPrint('SONUC fps=${st.fps} kamera=${st.cam.fps}');
    }
    await tap('Kurulum');
    await shot('02_kurulum_kamera');
    expect(all, isTrue, reason: 'işaretçiler görülmedi');

    st.startFloor();
    await wait(3000);
    st.markZ = 15; // videodaki gerçek yükseklik
    expect(st.makeFloor(90, 150), isNull);
    debugPrint('SONUC otomatik k=${st.floor!.k} cal=${st.floor!.cal} (beklenen 0,912)');
    expect(st.floor!.k, closeTo(0.912, 0.02));
    st.setFront(90);
    Future<bool> still(bool Function(double y) at) => till(() =>
        st.trk.pos != null && at(st.trk.pos!.y) && st.trk.mv == Mv.still, 60);
    Future<P> avg() async {
      await till(() => st.robotAvg() != null, 12);
      return st.robotAvg()!.$1;
    }

    expect(await still((y) => y < 50), isTrue);
    var a = await avg();
    expect(await still((y) => y > 90), isTrue);
    var z = await avg();
    debugPrint('SONUC olcek oncesi mesafe=${(z - a).len}');
    expect(st.setScale(a, z, 100), isNull);
    debugPrint('SONUC k=${st.floor!.k} (beklenen 0,912)');
    await shot('03_kurulum_ok');
    debugPrint('SONUC kayitta takip=${await st.cam.tryRec()}');
    await wait(1500);
    await back();

    // ---------- canlı takip (test yok) ----------
    await still((y) => y < 50);
    await tap('Canlı Takip');
    await till(() => st.trk.pos != null && st.trk.pos!.y < 50, 60);
    await still((y) => y < 50);
    st.clearLive();
    expect(await still((y) => y > 90), isTrue);
    await wait(1500);
    final net = (st.trk.pos! - st.trail.first).len;
    debugPrint('SONUC canli net=$net yol=${st.livePath} kayma=${st.shift.toJson()} kayit=${(await Recs.all()).length}');
    await shot('03b_canli');
    await t.drag(find.byType(Scrollable).first, const Offset(0, -700));
    await shot('03c_canli_harita');
    expect(net, closeTo(100, 4));
    await back();

    await tap('Test Başlat');
    await tap('Robot Yönlendirmesi');
    await shot('04_gorev');
    await tap('Teste geç');
    await till(() => st.trk.pos != null && st.trk.pos!.y > 90);
    expect(await still((y) => y < 50), isTrue);
    await till(() => st.canStart(Task.yon), 10);
    await tap('Testi Başlat');
    await wait(4000);
    await t.drag(find.byType(Scrollable).first, const Offset(0, 1500));
    await shot('05a_test_basi');
    await wait(3000);
    await shot('05b_test_basi');
    await till(() => st.trk.pos != null && st.trk.pos!.y > 70, 30);
    await t.drag(find.byType(Scrollable).first, const Offset(0, 1500));
    await shot('05_test_kamera');
    await till(() => st.run == null && !st.starting, 60);
    await wait(2500);
    await shot('06_sonuc');
    final r = st.lastRes!;
    debugPrint('SONUC hukum=${r['verdict']} ${r['why']} sim=${r['sim']} src=${r['src']}');
    debugPrint('SONUC olcut=${jsonEncode(r['crit'])}');
    debugPrint('SONUC gorunur=${r['metrics']['gorunur']}');
    debugPrint('SONUC olay=${jsonEncode(r['events'])}');
    final rec = (await Recs.byId('${r['id']}'))!;
    final ext = (await getExternalStorageDirectory())!;
    await rec.video.copy('${ext.path}/v.mp4');
    await rec.log.copy('${ext.path}/log.csv');
    await wait(4000);
    debugPrint('SONUC video=${await rec.video.exists() ? await rec.video.length() : -1} bayt');
    debugPrint('SONUC dogrula=${await Recs.check(rec.id)} ${await Recs.verify()}');
    await t.scrollUntilVisible(find.byTooltip('Oynat'), 200,
        scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(find.byTooltip('Oynat'));
    await wait(500);
    await t.tap(find.byTooltip('Oynat'));
    await wait(4000);
    await t.ensureVisible(find.byType(VideoPlayer));
    await wait(5000);
    await shot('07_video');
    await t.scrollUntilVisible(find.text('Hız – zaman'), 200,
        scrollable: find.byType(Scrollable).first);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -250));
    await shot('08_grafik');
    expect(r['verdict'], 'gecti');
    expect((r['crit'] as List).any((c) => c['key'] == 'kutu' && c['ok'] == true), isTrue);
    expect(await File(rec.video.path).length(), greaterThan(50000));
    await back();
    if (find.text('Geçmiş Testler').evaluate().isEmpty) await back();

    // ---------- hemen bitirilen test kamerayı bozmasın ----------
    await still((y) => y < 50);
    await till(() => st.canStart(Task.yon), 20);
    final f0 = st.start(Task.yon);
    await wait(150);
    await st.stop();
    await f0;
    await till(() => !st.busy, 20);
    await wait(3000);
    debugPrint('SONUC erken bitis=${st.lastRes?['verdict']} sure=${st.lastRes?['dur_s']} '
        'takip=${st.robotMark != null} kamera=${st.cam.ready} fps=${st.fps}');
    expect(st.robotMark, isNotNull);

    // ---------- yatay tutuş: çizim yine üstüne otursun ----------
    await tap('Kurulum');
    await SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft]);
    await wait(4000);
    await shot('08b_yatay');
    await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    await wait(3000);
    await back();

    // ---------- yedek mod ----------
    await till(() => st.trk.pos != null && st.trk.pos!.y > 90);
    await still((y) => y < 50);
    st.startFloor();
    await wait(27000);
    final e = st.makeApprox();
    debugPrint('SONUC yedek=$e');
    expect(e, isNull);
    st.setFront(90);
    await till(() => false, 3);
    P? lo, hi;
    // bir tam tur boyunca durduğu iki yeri bul
    for (var i = 0; i < 48; i++) {
      await wait(1000);
      final p = st.trk.pos;
      if (p == null || st.trk.mv != Mv.still) continue;
      if (lo == null || p.y < lo.y) lo = p;
      if (hi == null || p.y > hi.y) hi = p;
    }
    debugPrint('SONUC yedek mesafe=${(hi! - lo!).len} (gerçek 100)');
    expect((hi - lo).len, closeTo(100, 8));

    // ---------- simülasyon ----------
    await t.tap(find.byTooltip('Ayarlar'));
    await wait(1000);
    await tap('Simülasyon modu');
    await tap('Koyu');
    await shot('09_ayarlar');
    expect(st.simOn, isTrue);
    await tap('Açık');
    await back();
    await tap('Canlı Takip');
    await wait(7000);
    await shot('09b_canli_sim');
    expect(st.livePath, greaterThan(80));
    await back();
    for (final (ad, i) in [('Statik Denge', 0), ('Robot Yönlendirmesi', 1), ('Şarj Etme', 2), ('Bütünleşik Görev', 3)]) {
      await tap('Test Başlat');
      await tap(ad);
      await tap('Teste geç');
      await wait(2500);
      await tap('Testi Başlat');
      await wait(7000);
      if (i == 1) {
        await t.drag(find.byType(Scrollable).first, const Offset(0, 1500));
        await shot('10_sim_test');
      }
      await till(() => st.run == null && !st.starting, 90);
      await wait(1500);
      debugPrint('SONUC sim $ad=${st.lastRes!['verdict']} ${st.lastRes!['why']}');
      expect(st.lastRes!['verdict'], 'gecti', reason: ad);
      await back();
      if (find.text('Geçmiş Testler').evaluate().isEmpty) await back();
    }
    await tap('Geçmiş Testler');
    await wait(3000);
    await shot('11_gecmis');
    } catch (e, k) {
      debugPrint('SONUC DURDU $e');
      debugPrint('$k');
      await b.takeScreenshot('99_durdu');
      rethrow;
    } finally {
      FlutterError.onError = old;
    }
  }, timeout: const Timeout(Duration(minutes: 14)));
}
