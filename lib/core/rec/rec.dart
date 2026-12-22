import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path_provider/path_provider.dart';

import '../judge/judge.dart';
import 'ledger.dart';

/// Kayıt yazma arayüzü. YALNIZCA test yaşam döngüsü (Session) kullanır.
/// UI bu sınıfı değil, salt okunur [RecRead]'i görür.
class RecWrite {
  final Directory dir;
  final String id;
  late final IOSink _csv;

  RecWrite._(this.dir, this.id);

  static const cols =
      't_ms,wall_iso,tel_ok,bat,chg,tilt,x_cm,y_cm,yaw_deg,mv,dir,net_cm,kutu_x,kutu_y,cam_ok,evt';

  static Future<RecWrite> open(String id) async {
    final root = await Recs.root();
    final d = Directory('${root.path}/$id');
    await d.create(recursive: true);
    final w = RecWrite._(d, id);
    w._csv = File('${d.path}/log.csv').openWrite();
    w._csv.writeln(cols);
    return w;
  }

  void row(Smp s, double net, [String evt = '']) {
    String n(double? v) => v == null ? '' : v.toStringAsFixed(2);
    _csv.writeln([
      s.t,
      DateTime.now().toUtc().toIso8601String(),
      s.telOk ? 1 : 0,
      s.bat ?? '',
      s.chg ? 1 : 0,
      s.tilt.toStringAsFixed(1),
      n(s.p?.x),
      n(s.p?.y),
      n(s.yaw),
      s.mv.name,
      s.dir.name,
      net.toStringAsFixed(1),
      n(s.box?.x),
      n(s.box?.y),
      s.camOk ? 1 : 0,
      evt.replaceAll(',', ';'),
    ].join(','));
  }

  /// Videoyu, logu ve sonucu kapatır, özetleri hesaplar ve zincire mühürler.
  /// Bundan sonra kayıt değiştirilemez (değişirse doğrulama yakalar).
  Future<void> seal(Map<String, dynamic> result, {String? videoPath}) async {
    await _csv.flush();
    await _csv.close();
    final files = <String, String>{};
    if (videoPath != null) {
      final v = File(videoPath);
      if (await v.exists()) {
        final dst = File('${dir.path}/video.mp4');
        try {
          await v.rename(dst.path);
        } catch (_) {
          await v.copy(dst.path);
          await v.delete();
        }
        files['video.mp4'] = await fileSha(dst);
      }
    }
    files['log.csv'] = await fileSha(File('${dir.path}/log.csv'));
    result['files'] = files;
    final rf = File('${dir.path}/result.json');
    await rf.writeAsString(const JsonEncoder.withIndent('  ').convert(result), flush: true);
    files['result.json'] = await fileSha(rf);
    await (await Recs.ledger()).add('test', id, files, res: files['result.json']);
  }
}

/// Salt okunur kayıt erişimi (UI bunu kullanır). Silme / düzenleme yok.
class RecRead {
  final String id;
  final Map<String, dynamic> res;
  final Directory dir;
  RecRead(this.id, this.res, this.dir);

  File get video => File('${dir.path}/video.mp4');
  File get log => File('${dir.path}/log.csv');
  File get json => File('${dir.path}/result.json');
}

class Recs {
  static Future<Directory> root() async {
    final d = await getApplicationDocumentsDirectory();
    final r = Directory('${d.path}/records');
    if (!await r.exists()) await r.create(recursive: true);
    return r;
  }

  static Future<Ledger> ledger() async {
    final d = await getApplicationDocumentsDirectory();
    return Ledger(File('${d.path}/ledger.jsonl'));
  }

  /// Tüm kayıtları doğrular; ayrı isolate'ta, arayüz donmaz.
  static Future<String?> verify() async {
    final d = (await getApplicationDocumentsDirectory()).path;
    return _verify(d);
  }

  static Future<String?> _verify(String d) => Isolate.run(() async {
        try {
          return await Ledger(File('$d/ledger.jsonl')).verify(recs: Directory('$d/records'));
        } catch (e) {
          return 'Zincir okunamadı: $e';
        }
      });

  /// Kayıt başına durum: kimlik → null (sağlam) ya da hata.
  static Future<Map<String, String?>> check([String? only]) async {
    final d = (await getApplicationDocumentsDirectory()).path;
    return _check(d, only);
  }

  static Future<Map<String, String?>> _check(String d, String? only) => Isolate.run(
      () => Ledger(File('$d/ledger.jsonl')).check(Directory('$d/records'), only: only));

  static Future<RecRead?> byId(String id) async {
    for (final r in await all()) {
      if (r.id == id) return r;
    }
    return null;
  }

  static Future<List<RecRead>> all() async {
    final r = await root();
    final out = <RecRead>[];
    await for (final e in r.list()) {
      if (e is! Directory) continue;
      final f = File('${e.path}/result.json');
      if (!await f.exists()) continue;
      try {
        final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        out.add(RecRead(e.uri.pathSegments.where((s) => s.isNotEmpty).last, j, e));
      } catch (_) {}
    }
    out.sort((a, b) => b.id.compareTo(a.id));
    return out;
  }

  /// Uygulama test sırasında kapandıysa yarım kayıtları "kesintili — kaldı"
  /// olarak mühürler (silinmez). Zincire girmemiş bir result.json'a
  /// güvenilmez: hükmü ne olursa olsun kayıt "kaldı" mühürlenir.
  static Future<void> sealOrphans() async {
    final r = await root();
    final lg = await ledger();
    await lg.heal();
    final ids = {for (final x in await lg.read()) if (x['kind'] == 'test') x['id']};
    for (final e in await r.list().toList()) {
      if (e is! Directory) continue;
      final rf = File('${e.path}/result.json');
      final id = e.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (ids.contains(id)) continue;
      if (await rf.exists()) await rf.rename('${e.path}/muhursuz.json');
      final files = <String, String>{};
      for (final n in ['log.csv', 'video.mp4', 'muhursuz.json']) {
        final f = File('${e.path}/$n');
        if (await f.exists()) files[n] = await fileSha(f);
      }
      final res = {
        'schema': 1,
        'id': id,
        'verdict': 'kaldi',
        'end': 'kesintili',
        'why': 'Test sırasında uygulama kapandı — hükümsüz',
        'files': files,
      };
      await rf.writeAsString(const JsonEncoder.withIndent('  ').convert(res));
      files['result.json'] = await fileSha(rf);
      await lg.add('test', id, files, res: files['result.json']);
    }
  }
}
