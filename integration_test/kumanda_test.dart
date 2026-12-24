import 'package:cdtp_eval/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/fake_bot.dart';

void main() {
  final b = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final st = app.st;

  testWidgets('kumanda', (t) async {
    Future<void> wait([int ms = 1200]) async {
      final sw = Stopwatch()..start();
      while (sw.elapsedMilliseconds < ms) {
        await t.pump(const Duration(milliseconds: 60));
      }
    }

    Future<void> shot(String n) async {
      await wait(500);
      await b.takeScreenshot(n);
    }

    Future<void> tap(String s) async {
      final f = find.text(s);
      if (f.evaluate().isEmpty) {
        await t.drag(find.byType(Scrollable).first, const Offset(0, 3000));
        await wait(400);
      }
      if (f.evaluate().isEmpty) {
        await t.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
      }
      await t.ensureVisible(f.first);
      await wait(300);
      await t.tap(f.first);
      await wait(1000);
    }

    final f = FakeBot();
    await f.start();
    app.main();
    await wait(6000);
    await b.convertFlutterSurfaceToImage();
    await shot('k0_ana');
    st.host = f.host;
    await tap('Kumanda');
    await shot('k1_baglan');
    await tap('Bağlan');
    await wait(2000);
    await shot('k2_kilit');
    await tap('Kilidi kaldır');
    await shot('k3_kalibre');
    await tap('Kalibre et');
    await shot('k4_motor');
    await tap('Motorları aç');
    expect(f.armed, isTrue);
    await tap('Sürüş');
    expect(f.mode, 'drive');
    await shot('k5_surus');

    Offset at(String d) => t.getCenter(find.byKey(ValueKey('yon-$d')));
    final a = await t.startGesture(at('up'), pointer: 11);
    await wait(1200);
    expect(f.v, closeTo(0.2, 0.001));
    final c = await t.startGesture(at('left'), pointer: 12); // iki parmak
    await wait(800);
    expect(f.w, closeTo(0.4, 0.001));
    await shot('k6_ileri_sol');
    await c.up();
    await wait(500);
    expect(f.w, 0);
    expect(f.v, closeTo(0.2, 0.001));
    await a.up();
    await wait(400);
    expect(f.v, 0);
    expect(f.cmds.last, 'stop');
    expect(f.cmds, isNot(contains('#fren')));

    await tap('Adım adım');
    final g = await t.startGesture(at('up'), pointer: 13);
    await wait(900);
    await g.up();
    expect(f.cmds.where((x) => x == 'forward').length, 1);
    await tap('DUR');
    expect(f.cmds.last, 'stop');
    await shot('k7_adim');

    await tap('Motorları kapat (robot düşer, tutun)');
    await tap('Eldiven');
    for (final x in ['1 Düz el', '2 Ön', '3 Sağ']) {
      await tap(x);
    }
    expect(f.stage, 3);
    await tap('Motorları aç');
    void dbg(String a) => debugPrint('SONUC $a mod=${f.mode} arm=${f.armed} stage=${f.stage} on=${f.handOn} '
        'sahip=${f.owner} kalp=${f.beats} ctl=${st.bot?.mode}/${st.bot?.own}/${st.bot?.view}/${st.bot?.fresh} '
        'msg=${st.bot?.msg} son=${f.cmds.skip(f.cmds.length > 8 ? f.cmds.length - 8 : 0).toList()}');
    dbg('arm sonrasi');
    await shot('k7a_eldiven');
    dbg('goruntu sonrasi');
    await t.drag(find.byType(Scrollable).first, const Offset(0, -260));
    await shot('k7a2_eldiven');
    await tap('Eldiveni aç');
    expect(f.handOn, isTrue);
    await tap('Eldiven sürüyor');
    await shot('k7b_eldiven');
    await t.pageBack();
    await wait(4000); // ana ekranda eldiven açık kalmalı
    expect(f.handOn, isTrue);
    await tap('Kumanda');
    await tap('DUR');
    expect(f.mode, 'balance');

    await tap('Sürüş');
    final h = await t.startGesture(at('up'), pointer: 14);
    await wait(600);
    b.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(f.v, 0, reason: 'arka planda durmalı');
    b.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await wait(300);
    await h.up();

    await tap('Denge ayarları (PID)');
    await t.drag(find.byType(Scrollable).first, const Offset(0, -400));
    await shot('k8_pid');
    await tap('Motorları kapat (robot düşer, tutun)');
    expect(f.armed, isFalse);
    await t.pageBack();
    await wait(1000);
    // ana ekran veriyi almayı sürdürür
    expect(st.hub.fresh, isTrue);
    debugPrint('SONUC kumanda tamam komut=${f.cmds.length} kalp=${f.beats}');
  });
}
