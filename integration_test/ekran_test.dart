import 'package:cdtp_eval/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  final b = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('ekranlar', (t) async {
    Future<void> wait([int ms = 1500]) async {
      for (var i = 0; i < ms; i += 100) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> shot(String n) async {
      await wait(800);
      await b.takeScreenshot(n);
    }

    Future<void> tap(String s) async {
      final f = find.text(s);
      if (f.evaluate().isEmpty) {
        await t.scrollUntilVisible(f, 250, scrollable: find.byType(Scrollable).first);
      }
      await t.ensureVisible(f.first);
      await wait(500);
      await t.tap(f.first);
      await wait();
    }

    Future<void> back() async {
      await t.pageBack();
      await wait();
    }

    app.main();
    await wait(6000);
    await b.convertFlutterSurfaceToImage();
    await shot('1_ana');

    await tap('Robot Bağlantısı');
    await tap('Simülasyonu başlat');
    await wait(4000);
    await t.drag(find.byType(Scrollable).first, const Offset(0, 2000));
    await shot('2_baglanti');
    await back();

    await tap('Kurulum');
    await tap('Kamera simülasyonu (işaretçisiz geliştirme)');
    await shot('3_kurulum');
    await back();

    await tap('Test Başlat');
    await tap('Statik Denge');
    await shot('4_gorev');
    await tap('Teste geç');
    await shot('5_test_oncesi');
    await tap('Testi Başlat');
    await wait(8000);
    await shot('6_test_suruyor');
    await wait(32000);
    await shot('7_sonuc');
    await back();
    if (find.text('Geçmiş Testler').evaluate().isEmpty) await back();

    await tap('Geçmiş Testler');
    await shot('8_gecmis');
  }, timeout: const Timeout(Duration(minutes: 8)));
}
