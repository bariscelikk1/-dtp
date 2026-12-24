import 'package:cdtp_eval/core/ble/ctl.dart';
import 'package:cdtp_eval/core/ble/wifi_tel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_bot.dart';

Future<void> ms(int x) => Future.delayed(Duration(milliseconds: x));

void main() {
  late FakeBot f;
  late WifiTel t;
  setUp(() async {
    f = FakeBot();
    await f.start();
    t = WifiTel(f.host);
    await ms(700);
    t.ctl.view = true;
  });
  tearDown(() async {
    await t.stop();
    await f.stop();
  });

  Future<void> ready([String mode = 'drive']) async {
    for (final c in ['ota off', 'cal level', 'arm', 'mode $mode']) {
      expect(t.ctl.send(c), isTrue);
      await ms(250);
    }
    expect(t.ctl.ready, isTrue);
    expect(t.ctl.mode, mode);
  }

  test('Aç, sür, bırakınca dur', () async {
    await ready();
    t.ctl.drive(0.2, -0.4);
    await ms(1000);
    expect(f.v, 0.2);
    expect(f.w, -0.4);
    final n = f.cmds.where((c) => c.startsWith('drive')).length;
    expect(n, greaterThanOrEqualTo(4)); // akış sürüyor, robot frenlemiyor
    expect(f.cmds, isNot(contains('#fren')));
    t.ctl.drive(0, 0);
    await ms(200);
    expect(f.cmds.last, 'stop');
    expect(f.v, 0);
    await ms(500);
    expect(f.cmds.last, 'stop'); // arkasından sürüş gitmedi
  });

  test('Kumanda bizdeyken kalp atışı gider, robot kontrolü düşürmez', () async {
    await ready('glove');
    t.ctl.send('forward');
    await ms(3000);
    expect(f.beats, greaterThanOrEqualTo(4));
    expect(f.act, isTrue);
  });

  test('Geciken sürüş paketi durdurmadan sonra uygulanmaz', () async {
    await ready();
    f.slow = 300;
    t.ctl.drive(0.2, 0);
    await ms(150); // paket yolda
    t.ctl.stop();
    await ms(800);
    expect(f.v, 0);
    expect(f.cmds.last, 'stop');
  });

  test('Ekrandan çıkınca durur ve kumandayı bırakır', () async {
    await ready();
    t.ctl.drive(0.2, 0);
    await ms(400);
    t.ctl.view = false;
    t.ctl.leave();
    await ms(400);
    expect(f.v, 0);
    expect(f.owner, isNull);
    expect(f.armed, isTrue); // düşürmez, dengede kalır
  });

  test('Eldiven: ekrandan çıkınca da çalışır, kapanınca robot çıkar', () async {
    await ready('hand');
    for (final c in ['hand flat', 'hand front', 'hand right', 'hand on']) {
      t.ctl.send(c);
      await ms(250);
    }
    expect(f.handOn, isTrue);
    t.ctl.view = false; // test ekranına geçildi
    t.ctl.leave();
    await ms(4000);
    expect(f.mode, 'hand');
    expect(f.handOn, isTrue);
    expect(f.cmds, isNot(contains('stop')));
    await t.stop(); // bağlantı bırakıldı
    await ms(300);
    expect(f.mode, 'balance');
  });

  test('Test sırasında robot yanaşma moduna geçerse uygulama kesmez', () async {
    await ready('hand');
    t.ctl.view = false; // test ekranı
    t.ctl.leave();
    await ms(300);
    f.mode = 'dock'; // robot kendi yanaşıyor
    await ms(3500);
    expect(f.cmds, isNot(contains('stop')));
    expect(f.act, isTrue); // kalp atışı sürüyor
    f.mode = 'hold'; // bitti: kumanda bırakılır
    await ms(500);
    expect(f.owner, isNull);
  });

  test('Eldivenden otomatik yanaşma: test ekranı kesmez, oturunca biter', () async {
    await ready('hand');
    t.ctl.view = false;
    f.dockOn(); // robot IR görüp kendi başladı
    await ms(3500);
    expect(f.cmds, isNot(contains('stop')));
    expect(f.dock, isTrue);
    expect(f.act, isTrue);
    expect(t.ctl.docking, isTrue);
    expect(t.ctl.dockTxt, 'İstasyonu arıyor');
    f.docked('oturdu');
    await ms(500);
    expect(t.ctl.docking, isFalse);
    expect(t.ctl.dockTxt, contains('oturdu'));
  });

  test('Kumandadan yanaşma: ekrandan çıkınca sürer, DUR keser', () async {
    await ready('hold');
    t.ctl.send('dock on');
    await ms(400);
    t.ctl.view = false;
    t.ctl.leave();
    await ms(3200);
    expect(f.dock, isTrue);
    t.ctl.stop();
    await ms(300);
    expect(f.dock, isFalse);
    expect(t.ctl.docking, isFalse);
  });

  test('Günlüğün yeni kısmı', () {
    expect(Ctl.tail('ab', 'abcd'), 'cd');
    expect(Ctl.tail('', 'x'), 'x');
    final a = List.generate(40, (i) => 'satır $i').join('\n');
    expect(Ctl.tail(a, '${a.substring(90)}YENİ'), 'YENİ');
  });

  test('Veri donarsa sürüş kesilir', () async {
    await ready();
    t.ctl.drive(0.2, 0);
    await ms(400);
    f.dead = true;
    await ms(3200);
    expect(f.v, 0);
    expect(t.ctl.moving, isFalse);
  });

  test('Başkası sürerken komut reddedilir, onun hareketi kesilmez', () async {
    await ready();
    final u = WifiTel(f.host);
    await ms(700);
    u.ctl.view = true;
    t.ctl.drive(0.2, 0);
    await ms(300);
    u.ctl.drive(0.1, 0);
    await ms(300);
    expect(u.ctl.msg, contains('başka biri'));
    expect(f.v, 0.2);
    u.ctl.stop(); // durdurma herkese açık
    await ms(100);
    expect(f.cmds, contains('stop'));
    await u.stop();
  });

  test('Kısa kopmadan sonra aynı oturumla sürüş sürer', () async {
    await ready();
    for (final x in f.ws.toList()) {
      await x.close();
    }
    await ms(1800);
    expect(f.ids.length, 1);
    t.ctl.drive(0.2, 0);
    await ms(400);
    expect(f.v, 0.2);
  });

  test('Robot oturumu unutursa yenisi açılır', () async {
    await ready();
    f.ids.clear();
    f.owner = null;
    for (final x in f.ws.toList()) {
      await x.close();
    }
    await ms(3200);
    t.ctl.drive(0.2, 0);
    await ms(400);
    expect(f.v, 0.2);
  });

  test('Bağlı değilken komut gitmez; durdurma ulaşmazsa söyler', () async {
    await ready();
    await f.stop();
    await ms(2200);
    expect(t.ctl.send('arm'), isFalse);
    t.ctl.send('disarm');
    await ms(1500);
    expect(t.ctl.msg, contains('ULAŞMADI'));
  });

  test('Robotu bul', () async {
    expect(await findBot(port: f.port, first: ['127.0.0.1']), '127.0.0.1');
    expect(await isBot('127.0.0.1', port: 1), isFalse);
  });
}
