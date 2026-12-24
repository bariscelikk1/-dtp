import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Robotun web sunucusunun taklidi (RobotApi.h / RobotWeb.cpp kuralları).
class FakeBot {
  late HttpServer srv;
  final ws = <WebSocket>{};
  final cmds = <String>[]; // robotun uyguladığı komutlar
  final ids = <String, int>{}; // oturum -> son numara
  String? owner;
  int contact = 0, beats = 0, n = 0, slow = 0; // slow: sürüş cevabı gecikmesi (ms)
  bool armed = false, cal = false, ota = true, dead = false;
  String mode = 'hold', log = 'hazir';
  double v = 0, w = 0;
  int stage = 0;
  bool handOn = false;
  double hv = 0.2, hw = 0.3;
  int liveAt = 0;
  final sw = Stopwatch()..start();
  Timer? tm;

  int get now => sw.elapsedMilliseconds;
  bool get act => owner != null && now - contact < 2500;
  int get port => srv.port;
  String get host => '127.0.0.1:$port';

  Map get state => {
        'armed': armed, 'calibrated': cal, 'calibrating': false, 'busy': false,
        'pitch': 0.5, 'pitchRef': 0.0, 'distance': 0.12, 'speed': v, 'yaw': 0.0, 'yawRate': w,
        'mode': mode, 'fault': 'none', 'maxSpeed': 0.4, 'maxYawRate': 0.6,
        'samples': 0, 'calibrationSamples': 800, 'sampleAgeMs': 5, 'otaEnabled': ota,
        'balancePriority': false, 'gains': {'pitchKp': 1.5, 'beta': 0.2}, 'log': log, 'gainSave': 0,
        'handOnline': 1, 'handReady': handOn && armed ? 1 : 0, 'handStage': stage,
        'handEnabled': handOn ? 1 : 0, 'handF': 25.0, 'handR': 2.0,
        'handSpeedLimit': hv, 'handYawLimit': hw,
      };

  Future<void> start() async {
    srv = await HttpServer.bind('127.0.0.1', 0);
    srv.listen(_on);
    tm = Timer.periodic(const Duration(milliseconds: 100), (_) {
      // kalp atışı kesildi: robot eldiven modundan çıkar
      if (owner != null && !act) {
        owner = null;
        _cut();
      }
      if ((v != 0 || w != 0) && now - liveAt > 600) {
        v = w = 0;
        cmds.add('#fren'); // canlı komut kesildi
      }
      if (dead) return;
      for (final x in ws) {
        x.add(jsonEncode({'type': 'state', 'data': state}));
      }
    });
  }

  bool dock = false;
  void dockOn() {
    mode = 'drive';
    handOn = false;
    dock = true;
    log += '\nYanasma basladi. Birakmak icin stop veya dock off.\nYanasma: istasyonu ariyor (deneme 0)\n';
  }

  void docked(String x) {
    if (!dock) return;
    dock = false;
    if (x == 'oturdu') {
      armed = false;
      log += 'Yanasma: yanasti (deneme 0)\nYuvaya oturdu, motorlar kapali. Sarj isigini kontrol et.\n';
    }
  }

  void _cut() {
    if (mode == 'hand') mode = 'balance';
    handOn = false;
    v = w = 0;
  }

  Future<void> stop() async {
    tm?.cancel();
    for (final x in ws.toList()) {
      await x.close();
    }
    await srv.close(force: true);
  }

  Future<void> _on(HttpRequest q) async {
    final p = q.uri.path;
    void out(int c, Object b) {
      q.response.statusCode = c;
      q.response.write(jsonEncode(b));
      q.response.close();
    }

    if (p == '/ws') {
      final s = await WebSocketTransformer.upgrade(q);
      s.listen((m) {
        final j = jsonDecode(m as String);
        if (ids.containsKey(j['client'])) {
          ws.add(s);
        } else {
          s.add('{"type":"error","error":"session_expired"}');
        }
      }, onDone: () => ws.remove(s));
      return;
    }
    if (p == '/api/state') return out(200, state);
    if (p == '/api/session') {
      final t = (++n).toRadixString(16).padLeft(16, '0');
      ids[t] = 0;
      return out(201, {'client': t, 'leaseMs': 2500, 'apiVersion': 1});
    }
    final f = Uri.splitQueryString(await utf8.decoder.bind(q).join());
    final t = f['client'] ?? '';
    if (p == '/api/heartbeat') {
      if (!ids.containsKey(t)) return out(410, {'error': 'session_expired'});
      if (!act || owner != t) return out(409, {'error': 'not_controller'});
      contact = now;
      beats++;
      return out(200, {'control': true});
    }
    final c = f['cmd']!, id = int.tryParse(f['id'] ?? '') ?? 0;
    final em = c == 'stop' || c == 'disarm';
    final leased = c == 'arm' || c.startsWith('mode ') || c.startsWith('drive ') ||
        const ['forward', 'backward', 'left', 'right', 'dock on'].contains(c);
    if (!em && (id == 0 || t.length != 16)) return out(400, {'error': 'client_and_id_required'});
    if (slow > 0 && c.startsWith('drive ')) await Future.delayed(Duration(milliseconds: slow));
    if (!em && !ids.containsKey(t)) return out(410, {'error': 'session_expired'});
    if (ids.containsKey(t) && id > 0) {
      if (id <= ids[t]!) return out(409, {'error': 'stale_or_conflicting_id'});
      if ((leased || c.startsWith('cal ')) && act && owner != t) {
        return out(409, {'error': 'controller_busy'});
      }
      ids[t] = id;
    }
    if (em) {
      owner = null;
    } else if (leased) {
      owner = t;
      contact = now;
    }
    cmds.add(c);
    if (c == 'stop' && mode == 'drive') docked('bos');
    if (c == 'dock on') dockOn();
    if (c == 'stop') _cut();
    if (c == 'disarm') {
      armed = false;
      v = w = 0;
    }
    if (c == 'arm') armed = cal && !ota;
    if (c == 'ota off') ota = false;
    if (c == 'cal level') cal = true;
    if (c.startsWith('mode ')) {
      mode = c.substring(5);
      handOn = false;
    }
    if (mode == 'hand') {
      if (c == 'hand flat') stage = 1;
      if (c == 'hand front' && stage == 1) stage = 2;
      if (c == 'hand right' && stage == 2) stage = 3;
      if (c == 'hand on' && stage == 3) handOn = true;
      if (c == 'hand off') handOn = false;
      if (c.startsWith('hand limits ')) {
        final a = c.split(' ');
        hv = double.parse(a[2]);
        hw = double.parse(a[3]);
      }
    }
    if (c.startsWith('drive ') && armed && mode == 'drive') {
      final a = c.split(' ');
      v = double.parse(a[1]);
      w = double.parse(a[2]);
      liveAt = now;
    }
    out(202, {'id': id, 'status': 'queued', 'control': act && owner == t});
  }
}
