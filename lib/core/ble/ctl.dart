import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../clock.dart';

/// Sunucunun hata cevabı.
class CtlErr implements Exception {
  final int code;
  final String err;
  CtlErr(this.code, this.err);
}

String errTr(Object e) {
  if (e is! CtlErr) return 'Robottan cevap gelmedi. Bağlantıyı kontrol edin.';
  return const {
        'controller_busy': 'Robotu şu an başka biri sürüyor.',
        'command_queue_full': 'Robot meşgul, birazdan tekrar deneyin.',
        'session_expired': 'Oturum yenileniyor, tekrar deneyin.',
      }[e.err] ??
      'Robot komutu kabul etmedi (${e.code}).';
}

/// Robota komut gönderir; robotun web sayfasıyla aynı API ve kurallar:
/// komutlar numaralı, sürüş 150 ms'de bir, kalp atışı 500 ms'de bir.
/// Paket kesilirse robot kendiliğinden frenler. Başarısız hareket tekrarlanmaz.
class Ctl extends ChangeNotifier {
  final String host;
  final _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 2)
    ..idleTimeout = const Duration(seconds: 5);
  Map? s; // robotun son durumu
  int _at = -99999;
  String? _tok;
  int _id = 0, _stopId = 0;
  bool own = false; // kumanda bizde
  bool view = false; // Kumanda ekranı açık mı
  String msg = '', log = '';
  final _q = <String>[];
  (double, double)? _go; // m/s, rad/s
  int _liveAt = 0, _beatAt = 0;
  bool _busy = false, _dead = false;
  late final Timer _tm;

  Ctl(this.host) {
    _tm = Timer.periodic(const Duration(milliseconds: 40), (_) => _tick());
  }

  // ---------------- Durum ----------------

  bool get fresh =>
      !_dead && s != null && clock.ms() - _at < 1800 && ((s!['sampleAgeMs'] as num?) ?? 0) < 500;
  bool get armed => s?['armed'] == true;
  bool get ota => s?['otaEnabled'] == true;
  bool get calOk => s?['calibrated'] == true;
  bool get calOn => s?['calibrating'] == true;
  String get mode => s?['mode'] is String ? s!['mode'] as String : '';
  String? get fault => s?['fault'] is String && s!['fault'] != 'none' ? s!['fault'] as String : null;
  bool get moving => _go != null;
  bool get hand => mode == 'hand'; // eldiven modu
  bool docking = false; // robot istasyona kendi yanaşıyor (mod 'drive' görünür)
  String dockTxt = '';
  String _last = ''; // kabul edilen son komut
  /// Robot telefondan sürülmüyor: eldiven ya da robotun kendi yaptığı iş
  /// (istasyona yanaşma gibi, adını bilmediğimiz yeni modlar). Kesilmemeli.
  bool get auto => docking || !const {'', 'hold', 'balance', 'glove', 'drive'}.contains(mode);
  bool flag(String k) => s?[k] == true || s?[k] == 1;
  bool get ready => fresh && armed && !ota;
  double val(String k, [double d = 0]) => (s?[k] as num?)?.toDouble() ?? d;

  void open(String tok) {
    _tok = tok;
    _id = _stopId = 0;
    own = false;
  }

  void onState(Map d) {
    final was = s;
    s = d;
    _at = clock.ms();
    if (d['log'] is String) {
      _dockLog(tail(log, d['log']));
      log = d['log'];
    }
    if (was == null) {
      if (d['mode'] != 'drive' || d['armed'] != true) docking = false; // eski günlük satırı
    } else {
      // eldivenden sürüşe biz geçirmedik: robot yanaşmaya kendi başladı
      if (was['mode'] == 'hand' && d['mode'] == 'drive' && _last != 'mode drive') docking = true;
      if (was['mode'] == 'drive' && d['mode'] != 'drive' || was['armed'] == true && d['armed'] != true) {
        docking = false;
      }
    }
    // mod değişti ya da motorlar kapandı: basılı tuş yeni modda sürmesin
    if (was != null && (was['mode'] != d['mode'] || (was['armed'] == true && d['armed'] != true))) {
      _go = null;
    }
    notifyListeners();
  }

  /// Günlüğün yeni eklenen kısmı (robot eski satırları baştan siler).
  static String tail(String old, String now) {
    if (old.isEmpty || now.startsWith(old)) return now.substring(old.length);
    final k = old.length > 60 ? old.substring(old.length - 60) : old;
    final i = now.lastIndexOf(k);
    return i < 0 ? now : now.substring(i + k.length);
  }

  static const _dockTr = {
    'istasyonu ariyor': 'İstasyonu arıyor',
    'konumuna bakiyor': 'Konumuna bakıyor',
    'yana donuyor': 'Hizalanıyor',
    'yana gidiyor': 'Hizalanıyor',
    'geri donuyor': 'Hizalanıyor',
    'yaklasiyor': 'İstasyona yaklaşıyor',
    'geri cekiliyor': 'Geri çekilip yeniden deniyor',
    'yanasti': 'İstasyona oturdu',
    'basarisiz': 'Yanaşma başarısız',
  };

  /// Yanaşma durumu robotun verisinde yok, yalnız günlükte yazıyor.
  void _dockLog(String t) {
    for (final l in t.split('\n')) {
      final x = RegExp(r'Yanasma: ([a-z ]+)').firstMatch(l)?.group(1)?.trim();
      if (x != null) {
        docking = !const {'bos', 'basarisiz', 'yanasti'}.contains(x);
        dockTxt = _dockTr[x] ?? '';
      } else if (l.contains('Yanasma basladi')) {
        docking = true;
        dockTxt = 'Yanaşma başladı';
      } else if (l.contains('Yuvaya oturdu')) {
        docking = false;
        dockTxt = 'İstasyona oturdu, motorlar kapandı';
      } else if (l.contains('Yanasma reddedildi')) {
        docking = false;
        dockTxt = 'Başlamadı: oturma kontağı zaten kapalı (G23)';
      } else if (l.contains('Yanasma birakildi') || l.contains('Yanasma icin once arm')) {
        docking = false;
        dockTxt = '';
      }
    }
  }

  void lost() {
    _go = null;
    _q.clear();
    _at = -99999;
    if (!_dead) notifyListeners();
  }

  // ---------------- Komutlar ----------------

  /// Sıraya komut koyar. Durdurma komutları sırayı beklemez.
  bool send(String c) {
    if (c == 'stop' || c == 'disarm') {
      _urgent(c);
      return true;
    }
    if (!fresh) return _say('Robot bağlı değil, komut gönderilmedi.');
    if (_q.length >= 4) return _say('Önceki komutlar bitsin.');
    _q.add(c);
    return true;
  }

  bool _say(String m) {
    msg = m;
    notifyListeners();
    return false;
  }

  /// Basılı tutarak sürüş. (0, 0) = bırakıldı: frenle.
  void drive(double v, double w) {
    if (v == 0 && w == 0) {
      if (_go != null) stop();
      return;
    }
    if (ready && mode == 'drive') _go = (v, w);
  }

  /// Hareketi keser, robot dengede kalır.
  void stop() => _urgent('stop');

  /// Ekran kapanırken / telefon kilitlenirken: biz sürüyorsak durdur.
  /// Eldiven modunda durdurma: robot kalp atışı kesilince (2,5 s) eldivenden
  /// çıkıyor; test ekranındayken de bağ sürmeli.
  void leave() {
    if (auto) {
      _q.clear();
      return;
    }
    final on = moving || own;
    _go = null;
    _q.clear();
    if (on) stop();
  }

  Future<void> _urgent(String c) async {
    _go = null;
    _q.clear();
    docking = false;
    // cevap gelmezse iki kez daha dene; aynı numara robotta tek kez işlenir
    final tok = _tok, id = tok == null ? null : (_stopId = ++_id);
    own = false;
    for (var i = 0; i < 3; i++) {
      try {
        await _post('command', {if (id != null) 'client': tok!, if (id != null) 'id': '$id', 'cmd': c});
        _say(c == 'stop' ? 'Durduruldu.' : 'Motorlar kapatıldı.');
        return;
      } on CtlErr catch (e) {
        if (id != null && id != _stopId) return; // arkasından yeni durdurma gitti
        if (e.code != 410 && e.code != 409) break;
        try {
          await _post('command', {'cmd': c}); // oturumsuz da kabul edilir
          _say(c == 'stop' ? 'Durduruldu.' : 'Motorlar kapatıldı.');
          return;
        } catch (_) {}
      } catch (_) {}
      if (_dead) return;
    }
    if (!_dead) _say('DURDURMA ULAŞMADI! Robotu elle tutun.');
  }

  Future<void> _tick() async {
    if (_busy || _dead) return;
    if (_go != null && !(ready && mode == 'drive')) _go = null; // bağlantı dondu
    if (own && !view && !auto) return leave(); // geç gelen cevap kumandayı bizde bırakmasın
    final tok = _tok, now = clock.ms();
    if (tok == null) return;
    String? c;
    var beat = false;
    if (own && fresh && now - _beatAt >= 500) {
      beat = true;
    } else if (_q.isNotEmpty) {
      c = _q.removeAt(0);
    } else if (_go != null && now - _liveAt >= 150) {
      c = 'drive ${_go!.$1.toStringAsFixed(3)} ${_go!.$2.toStringAsFixed(3)}';
      _liveAt = now;
    }
    if (c == null && !beat) return;
    _busy = true;
    final id = beat ? 0 : ++_id;
    try {
      if (beat) {
        _beatAt = now;
        final r = await _post('heartbeat', {'client': tok}, 900);
        own = own && r['control'] == true;
      } else {
        final r = await _post('command', {'client': tok, 'id': '$id', 'cmd': c!});
        if (id > _stopId) {
          own = r['control'] == true;
          if (c == 'dock on') {
            docking = true;
          } else if (c.startsWith('drive ') || c.startsWith('mode ')) {
            docking = false; // robot da yanaşmayı bırakır
          }
          _last = c;
          if (!c.startsWith('drive ')) msg = '';
        }
      }
    } catch (e) {
      // araya giren durdurma eski komutu düşürür: beklenen durum
      // atlanan kalp atışı: süre dolmadan yenisi gider, kumandayı bırakma
      final skip = beat && e is! CtlErr;
      if (!_dead && !skip && (beat || id > _stopId)) {
        _go = null;
          _q.clear();
        own = false;
        if (!beat) msg = errTr(e);
      }
    } finally {
      _busy = false;
      if (!_dead) notifyListeners();
    }
  }

  Future<Map> _post(String path, Map<String, String> body, [int ms = 2000]) async {
    Future<Map> run() async {
      final b = utf8.encode(Uri(queryParameters: body).query);
      final r = await _http.postUrl(Uri.parse('http://$host/api/$path'));
      r.headers.contentType = ContentType('application', 'x-www-form-urlencoded');
      r.contentLength = b.length;
      r.add(b);
      final a = await r.close();
      final t = await a.transform(utf8.decoder).join();
      Object? j;
      try {
        j = jsonDecode(t);
      } catch (_) {}
      if (a.statusCode >= 300) {
        throw CtlErr(a.statusCode, j is Map ? '${j['error']}' : '');
      }
      return j is Map ? j : {};
    }

    return run().timeout(Duration(milliseconds: ms));
  }

  Future<void> close() async {
    if (_dead) return;
    _tm.cancel();
    if (moving || own) {
      await _urgent('stop').timeout(const Duration(milliseconds: 1500), onTimeout: () {});
    }
    _dead = true;
    _http.close(force: true);
  }
}

/// Robotun bilinen adresleri: kendi ağı, ortak ağdaki adı, eski adı.
const botHosts = ['192.168.4.1', 'denge-sadik.local', 'robot.local'];

/// Aynı ağdaki robotu arar: önce bilinen adresler, sonra ağdaki tüm adresler.
Future<String?> findBot({int port = 80, List<String> first = botHosts}) async {
  final ok = await Future.wait([for (final h in first) isBot(h, port: port, ms: 1500)]);
  for (var i = 0; i < first.length; i++) {
    if (ok[i]) return first[i];
  }
  final nets = <String>{};
  for (final n in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
    if (RegExp('rmnet|ccmni|pdp_ip|tun').hasMatch(n.name)) continue; // mobil veri
    for (final a in n.addresses) {
      final p = a.address.split('.').map(int.parse).toList();
      final lan = p[0] == 192 && p[1] == 168 || p[0] == 172 && p[1] >= 16 && p[1] < 32 || p[0] == 10;
      if (lan) nets.add('${p[0]}.${p[1]}.${p[2]}');
    }
  }
  final l = [for (final n in nets) for (var i = 1; i < 255; i++) '$n.$i'];
  String? got;
  var k = 0;
  Future<void> work() async {
    while (got == null && k < l.length) {
      final h = l[k++];
      if (await isBot(h, port: port, ms: 700)) got ??= h;
    }
  }

  await Future.wait([for (var i = 0; i < 40; i++) work()]);
  return got;
}

Future<bool> isBot(String h, {int port = 80, int ms = 700}) async {
  try {
    final t = Duration(milliseconds: ms);
    final s = await Socket.connect(h, port, timeout: t).timeout(t * 2);
    s.destroy();
  } catch (_) {
    return false;
  }
  final c = HttpClient()..connectionTimeout = const Duration(seconds: 2);
  try {
    final r = await (await c.getUrl(Uri.parse('http://$h:$port/api/state?log=0'))).close();
    final t = await r.transform(utf8.decoder).join().timeout(const Duration(seconds: 2));
    final j = jsonDecode(t);
    return j is Map && j['armed'] is bool && j['pitch'] is num;
  } catch (_) {
    return false;
  } finally {
    c.close(force: true);
  }
}
