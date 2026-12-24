import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'ctl.dart';
import 'tel.dart';

/// Robotun Wi-Fi telemetrisi (robot_esp32: /api/session + /ws).
/// Komutlar [ctl] üzerinden gider (Kumanda ekranı). 10 Hz veriyi 1 Hz pakete indirir.
class WifiTel implements TelSrc {
  final String host; // 'robot.local' veya IP
  final Duration period, quiet;
  final _raw = StreamController<String>.broadcast();
  final _conn = StreamController<Conn>.broadcast();
  final _http = HttpClient()..connectionTimeout = const Duration(seconds: 3);
  late final ctl = Ctl(host); // kumanda
  WebSocket? _ws;
  String? _tok; // robotun verdiği oturum
  Timer? _tm;
  bool _stop = false;
  Map? _last; // son örnek
  double _max = 0; // periyottaki en büyük |pitch|
  int _seq = 0;

  WifiTel(this.host,
      {this.period = const Duration(seconds: 1),
      this.quiet = const Duration(seconds: 2)}) {
    _tm = Timer.periodic(period, (_) => _send());
    scheduleMicrotask(_run);
  }

  @override
  bool get sim => false;
  @override
  Stream<String> get raw => _raw.stream;
  @override
  Stream<Conn> get conn => _conn.stream;

  Future<void> _run() async {
    var first = true;
    while (!_stop) {
      _conn.add(first ? Conn.connecting : Conn.retry);
      first = false;
      try {
        await _listen();
      } catch (_) {}
      _ws?.close();
      _ws = null;
      ctl.lost();
      _last = null;
      _max = 0;
      if (!_stop) await Future.delayed(const Duration(seconds: 1));
    }
  }

  /// Bağlantı kopana (veya [quiet] kadar susana) dek dinler.
  Future<void> _listen() async {
    // kısa kopmada aynı oturum sürer; yenisi 'başka biri sürüyor'a takılırdı
    if (_tok == null) {
      final req = await _http.postUrl(Uri.parse('http://$host/api/session'));
      req.contentLength = 0;
      final res = await req.close().timeout(const Duration(seconds: 3));
      final body = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 3));
      _tok = (jsonDecode(body) as Map)['client'] as String;
      if (_stop) return;
      ctl.open(_tok!);
    }
    final ws = await WebSocket.connect('ws://$host/ws',
            compression: CompressionOptions.compressionOff)
        .timeout(const Duration(seconds: 3));
    if (_stop) {
      ws.close();
      return;
    }
    _ws = ws;
    ws.add(jsonEncode({'type': 'subscribe', 'client': _tok}));
    var on = false;
    await for (final m in ws.timeout(quiet)) {
      final j = jsonDecode(m as String);
      if (j['type'] == 'error') {
        _tok = null; // oturum düşmüş: yeniden aç
        return;
      }
      final d = j['data'];
      if (j['type'] != 'state' || d is! Map || d['pitch'] is! num) continue;
      ctl.onState(d);
      // kontrol döngüsü donmuşsa eski veriyi taze sayma
      if ((d['sampleAgeMs'] as num? ?? 0) > 500) continue;
      if (!on) {
        on = true;
        _conn.add(Conn.on);
      }
      _last = d;
      final a = (d['pitch'] as num).toDouble().abs();
      if (a > _max) _max = a;
    }
  }

  void _send() {
    final d = _last;
    if (d == null || _stop) return;
    _raw.add(jsonEncode(pack(d, _max, ++_seq)));
    _last = null; // yeni örnek gelmeden tekrar gönderme
    _max = 0;
  }

  /// Robotun durum JSON'unu uygulamanın paketine çevirir.
  static Map<String, dynamic> pack(Map d, double max, int seq) {
    final fault = d['fault'];
    final mode = fault is String && fault != 'none'
        ? 'fault'
        : d['armed'] != true
            ? 'idle'
            : d['balancePriority'] == true
                ? 'recover'
                : 'balance';
    return {
      'tilt': d['pitch'],
      'tmax': max,
      'mode': mode,
      'seq': seq,
      // pil ve şarj kablosu bağlı değilse robot bunları göndermez
      if (d['bat'] is num) 'bat': d['bat'],
      if (d['batV'] is num) 'v': d['batV'],
      if (d['chg'] is bool) 'chg': d['chg'],
    };
  }

  @override
  Future<void> stop() async {
    _stop = true;
    _tm?.cancel();
    await ctl.close();
    _ws?.close();
    _http.close(force: true);
    _conn.add(Conn.off);
  }
}
