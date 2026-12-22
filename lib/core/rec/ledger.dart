import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../cfg.dart';

/// Dosyanın SHA-256 özeti (akışlı; büyük videoda belleği şişirmez).
Future<String> fileSha(File f) async =>
    (await sha256.bind(f.openRead()).first).toString();

String strSha(String s) => sha256.convert(utf8.encode(s)).toString();

/// SHA-256 karma zinciri. Her girdi bir öncekinin hash'ini içerir;
/// tek bayt değişse bile "Kayıtları Doğrula" bozulmayı yakalar.
/// Not: değişikliği tespit eder (tamper-evident); mutlak güvenlik değildir.
class Ledger {
  final File file;
  Ledger(this.file);

  static const zero =
      '0000000000000000000000000000000000000000000000000000000000000000';

  Future<List<Map<String, dynamic>>> read() async {
    if (!await file.exists()) return [];
    final out = <Map<String, dynamic>>[];
    for (final l in await file.readAsLines()) {
      if (l.trim().isEmpty) continue;
      out.add(jsonDecode(l) as Map<String, dynamic>);
    }
    return out;
  }

  static String hashOf(Map<String, dynamic> e) {
    final body = Map<String, dynamic>.from(e)..remove('hash');
    return strSha('${e['prev']}${canon(body)}');
  }

  static Future<void> _last = Future.value(); // yazmalar sıraya girer

  /// Zincire yeni girdi ekler. [kind]: test / note / cfg.
  Future<Map<String, dynamic>> add(String kind, String id,
      Map<String, String> files, {String? res, String? text}) {
    final f = _last.then((_) => _add(kind, id, files, res: res, text: text));
    _last = f.then((_) {}, onError: (_) {});
    return f;
  }

  /// Yazarken uygulama kapandıysa yarım kalan son satırı ayrı dosyaya alır.
  /// Tam (satır sonu olan) girdilere dokunmaz.
  Future<void> heal() async {
    if (!await file.exists()) return;
    final s = utf8.decode(await file.readAsBytes(), allowMalformed: true);
    if (s.isEmpty || s.endsWith('\n')) return;
    final i = s.lastIndexOf('\n') + 1, part = s.substring(i);
    var ok = false;
    try {
      ok = (jsonDecode(part) as Map)['hash'] != null;
    } catch (_) {}
    if (!ok) {
      await File('${file.path}.yarim').writeAsString('$part\n', mode: FileMode.append);
    }
    await file.writeAsString(ok ? '$s\n' : s.substring(0, i), flush: true);
  }

  Future<Map<String, dynamic>> _add(String kind, String id,
      Map<String, String> files, {String? res, String? text}) async {
    await heal();
    final all = await read();
    final prev = all.isEmpty ? zero : all.last['hash'] as String;
    final e = <String, dynamic>{
      'n': all.length,
      'ts': DateTime.now().toUtc().toIso8601String(),
      'kind': kind,
      'id': id,
      'files': files,
      if (res != null) 'res_sha': res,
      if (text != null) 'text': text,
      'prev': prev,
    };
    e['hash'] = hashOf(e);
    await file.writeAsString('${jsonEncode(e)}\n', mode: FileMode.append, flush: true);
    return e;
  }

  /// Tek kaydın dosyaları mühürlendiği gibi mi?
  static Future<String?> _files(Map<String, dynamic> e, Directory recs) async {
    final files = (e['files'] as Map).cast<String, String>();
    final dir = Directory('${recs.path}/${e['id']}');
    if (await dir.exists()) {
      await for (final x in dir.list()) {
        final name = x.uri.pathSegments.where((s) => s.isNotEmpty).last;
        if (!files.containsKey(name) && !name.endsWith('.pdf')) {
          return 'Kayıt ${e['id']}: $name sonradan eklenmiş';
        }
      }
    }
    for (final kv in files.entries) {
      final f = File('${recs.path}/${e['id']}/${kv.key}');
      if (!await f.exists()) return 'Kayıt ${e['id']}: ${kv.key} yok';
      if (await fileSha(f) != kv.value) {
        return 'Kayıt ${e['id']}: ${kv.key} değiştirilmiş';
      }
    }
    return null;
  }

  /// Kayıt başına doğrulama: kimlik → null (sağlam) ya da hata.
  /// Zincir bozuksa hiçbir kayda "sağlam" denmez.
  Future<Map<String, String?>> check(Directory recs, {String? only}) async {
    final out = <String, String?>{};
    if (!await recs.exists()) return out;
    String? bad;
    var all = <Map<String, dynamic>>[];
    try {
      all = await read();
      bad = await verify();
    } catch (_) {
      bad = 'Zincir okunamadı';
    }
    final by = {for (final e in all) if (e['kind'] == 'test') e['id']: e};
    await for (final d in recs.list()) {
      if (d is! Directory) continue;
      final id = d.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (only != null && id != only) continue;
      final e = by[id];
      try {
        out[id] = bad ?? (e == null ? 'Kayıt zincirde yok' : await _files(e, recs));
      } catch (_) {
        out[id] = 'Kayıt okunamadı';
      }
    }
    return out;
  }

  /// Zinciri ve (verilirse) kayıt dosyalarını doğrular.
  /// Dönüş: null = sağlam; aksi halde bozuk halkanın açıklaması.
  Future<String?> verify({Directory? recs}) async {
    final all = await read();
    var prev = zero;
    for (final e in all) {
      if (e['prev'] != prev) return 'Halka ${e['n']}: önceki hash uyuşmuyor';
      if (hashOf(e) != e['hash']) return 'Halka ${e['n']}: içerik değişmiş';
      prev = e['hash'] as String;
      if (recs != null && e['kind'] == 'test') {
        final x = await _files(e, recs);
        if (x != null) return x;
      }
    }
    // zincirin sonu silinmiş ya da elle kayıt eklenmişse yakala
    if (recs != null && await recs.exists()) {
      final ids = {for (final e in all) if (e['kind'] == 'test') e['id']};
      await for (final d in recs.list()) {
        if (d is! Directory) continue;
        if (!await File('${d.path}/result.json').exists() &&
            !await File('${d.path}/log.csv').exists()) {
          continue;
        }
        final id = d.uri.pathSegments.where((s) => s.isNotEmpty).last;
        if (!ids.contains(id)) return 'Kayıt $id zincirde yok';
      }
    }
    return null;
  }
}
