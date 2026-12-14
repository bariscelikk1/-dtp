import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Ö5 oturumu: aynı bütünleşik görevin 4 bağımsız denemesi.
/// Her BAŞLATILAN deneme oturuma yazılır; silinemez, seçilemez.
class O5 {
  final String sid;
  final List<String> ids;
  O5(this.sid, this.ids);

  bool get full => ids.length >= 4;
  Map<String, dynamic> toJson() => {'sid': sid, 'ids': ids};
  static O5 fromJson(Map j) =>
      O5(j['sid'] as String, (j['ids'] as List).cast<String>().toList());
}

class O5Store {
  static Future<File> _f() async =>
      File('${(await getApplicationDocumentsDirectory()).path}/o5.json');

  static Future<List<O5>> all() async {
    try {
      final f = await _f();
      if (!await f.exists()) return [];
      return (jsonDecode(await f.readAsString()) as List)
          .map((e) => O5.fromJson(e as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> save(List<O5> l) async =>
      (await _f()).writeAsString(jsonEncode(l.map((e) => e.toJson()).toList()));

  static Future<O5> open() async {
    final l = await all();
    final s = O5(DateTime.now().toIso8601String().substring(0, 19).replaceAll(':', '-'), []);
    l.add(s);
    await save(l);
    return s;
  }

  /// Denemeyi oturuma ekler (test başlarken çağrılır).
  static Future<void> add(String sid, String id) async {
    final l = await all();
    for (final s in l) {
      if (s.sid == sid && !s.full) s.ids.add(id);
    }
    await save(l);
  }
}
