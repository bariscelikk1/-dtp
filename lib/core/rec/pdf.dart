import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'rec.dart';

/// Log satırı (PDF grafikleri için).
class LogRow {
  final double t;
  final double? x, y;
  final double tilt;
  LogRow(this.t, this.x, this.y, this.tilt);
}

Future<List<LogRow>> readLog(File f) async {
  if (!await f.exists()) return [];
  final lines = await f.readAsLines();
  if (lines.isEmpty) return [];
  final h = lines.first.split(',');
  int i(String k) => h.indexOf(k);
  final it = i('t_ms'), ix = i('x_cm'), iy = i('y_cm'), ilt = i('tilt');
  final out = <LogRow>[];
  for (final l in lines.skip(1)) {
    final c = l.split(',');
    if (c.length < h.length - 1) continue;
    out.add(LogRow(
      (double.tryParse(c[it]) ?? 0) / 1000,
      double.tryParse(c[ix]),
      double.tryParse(c[iy]),
      double.tryParse(c[ilt]) ?? 0,
    ));
  }
  return out;
}

/// Logdan hız (cm/s): gürültüyü bastırmak için 0,6 s'lik pencere farkı.
List<(double, double)> speeds(List<LogRow> log) {
  final l = log.where((e) => e.x != null && e.y != null).toList();
  final out = <(double, double)>[];
  var j = 0;
  for (var i = 0; i < l.length; i++) {
    while (l[i].t - l[j].t > 0.65) {
      j++;
    }
    final dt = l[i].t - l[j].t;
    if (dt < 0.3) continue;
    final dx = l[i].x! - l[j].x!, dy = l[i].y! - l[j].y!;
    out.add((l[i].t, sqrt(dx * dx + dy * dy) / dt));
  }
  return out;
}

String _n(num? v, [int d = 1]) => v == null ? '—' : v.toStringAsFixed(d).replaceAll('.', ',');

Future<pw.ThemeData> _theme() async {
  final base = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'));
  return pw.ThemeData.withFont(base: base, bold: bold);
}

const _navy = PdfColor.fromInt(0xFF1B2F55);
const _ok = PdfColor.fromInt(0xFF2E7D4F);
const _bad = PdfColor.fromInt(0xFFC0392B);

pw.Widget _head(String title) => pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 6),
      decoration: const pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(color: _navy, width: 2))),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text('YTÜ EEF ÇDTP — İki Tekerlekli Ev İçi Hasta Destek Robotu',
              style: const pw.TextStyle(fontWeight: pw.FontWeight.bold, color: _navy)),
          pw.Text('BLM4991 · Grup 83 · Modül D Mobil Değerlendirme', style: const pw.TextStyle(fontSize: 9)),
        ]),
        pw.Text(title, style: const pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
      ]),
    );

pw.Widget _sim() => pw.Container(
      width: double.infinity,
      color: PdfColors.amber,
      padding: const pw.EdgeInsets.all(4),
      child: pw.Text('SİMÜLASYON / TEST KAYDI — resmî sonuç değildir',
          textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontWeight: pw.FontWeight.bold)),
    );

/// Bir test kaydından PDF rapor üretir; dosyayı kayıt klasörüne yazar.
/// (Rapor ayrı bir çıktıdır; mühürlü kayıt dosyalarını değiştirmez.)
Future<File> makePdf(RecRead r) async {
  final res = r.res;
  final log = await readLog(r.log);
  final doc = pw.Document(theme: await _theme());
  final pass = res['verdict'] == 'gecti';
  final crit = (res['crit'] as List? ?? []).cast<Map>();
  final m = (res['metrics'] as Map?) ?? {};
  final files = (res['files'] as Map?) ?? {};
  final fl = (res['calib'] as Map?)?['floor'] as Map?;
  final w = (fl?['w'] as num?)?.toDouble() ?? 200;
  final d = (fl?['d'] as num?)?.toDouble() ?? 170;
  final notes = (await (await Recs.ledger()).read())
      .where((e) => e['kind'] == 'note' && e['id'] == res['id'])
      .toList();
  final pts = log.where((e) => e.x != null && e.y != null).toList();

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(28),
    header: (_) => _head('Test Raporu'),
    footer: (c) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('Kayıt ${res['id']} · Sayfa ${c.pageNumber}/${c.pagesCount}',
            style: const pw.TextStyle(fontSize: 8))),
    build: (_) => [
      if (res['sim'] == true) _sim(),
      pw.SizedBox(height: 10),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('${res['task_ad'] ?? res['task']}',
                style: const pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
            pw.Text('Başlangıç (UTC): ${res['t0_utc'] ?? '—'}'),
            pw.Text('Süre: ${_n(res['dur_s'] as num?)} s (±2 s tolerans)'),
            pw.Text('Bitiş: ${{'manual': 'Elle', 'auto': 'Otomatik', 'timeout': 'Süre doldu', 'kesintili': 'Kesintili'}[res['end']] ?? res['end']}'),
            pw.Text('Gerekçe: ${res['why'] ?? ''}'),
            if (res['approx'] == true)
              pw.Text('YAKLAŞIK ÖLÇÜM: yedek mod, zemin işaretçisi kullanılmadı',
                  style: const pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          ]),
        ),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: pw.BoxDecoration(
              border: pw.Border.all(color: pass ? _ok : _bad, width: 2),
              borderRadius: pw.BorderRadius.circular(8)),
          child: pw.Text(pass ? 'GEÇTİ' : 'KALDI',
              style: pw.TextStyle(fontSize: 30, fontWeight: pw.FontWeight.bold, color: pass ? _ok : _bad)),
        ),
      ]),
      pw.SizedBox(height: 14),
      pw.Text('Ölçütler', style: const pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13)),
      pw.SizedBox(height: 4),
      pw.TableHelper.fromTextArray(
        headers: ['Ölçüt', 'Ölçülen', 'Eşik', 'Sonuç'],
        data: [
          for (final c in crit)
            ['${c['ad']}', '${c['deger']}', '${c['esik']}', c['ok'] == true ? '✓' : '✗'],
          if (!crit.any((c) => c['key'] == 'kutu'))
            ['Kutu durumu', 'Otomatik doğrulanmadı', 'Jüri gözlemi', '—'],
        ],
        headerStyle: const pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
        headerDecoration: const pw.BoxDecoration(color: _navy),
        cellStyle: const pw.TextStyle(fontSize: 9),
      ),
      pw.SizedBox(height: 12),
      pw.Text('Metrikler', style: const pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13)),
      pw.Text('Net mesafe: ${_n(m['net_cm'] as num?)} cm · Yol: ${_n(m['yol_cm'] as num?)} cm · '
          'En büyük sapma: ${_n(m['sapma_cm'] as num?)} cm · '
          'İşaretçi görünürlüğü: %${(((m['gorunur'] as num?) ?? 0) * 100).round()}'),
      pw.SizedBox(height: 12),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text('İz haritası (yukarıdan, cm)', style: const pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.SizedBox(
            height: 180,
            child: pw.CustomPaint(
              size: const PdfPoint(240, 180),
              painter: (g, s) {
                final sc = min(s.x / w, s.y / d);
                g.setStrokeColor(PdfColors.grey600);
                g.drawRect(0, 0, w * sc, d * sc);
                g.strokePath();
                if (pts.length > 1) {
                  g.setStrokeColor(_navy);
                  g.setLineWidth(1.5);
                  g.moveTo(pts.first.x! * sc, pts.first.y! * sc);
                  for (final p in pts.skip(1)) {
                    g.lineTo(p.x! * sc, p.y! * sc);
                  }
                  g.strokePath();
                  g.setFillColor(_ok);
                  g.drawEllipse(pts.first.x! * sc, pts.first.y! * sc, 3, 3);
                  g.fillPath();
                  g.setFillColor(_bad);
                  g.drawEllipse(pts.last.x! * sc, pts.last.y! * sc, 3, 3);
                  g.fillPath();
                }
              },
            ),
          ),
          pw.Text('Yeşil: başlangıç · Kırmızı: son konum', style: const pw.TextStyle(fontSize: 8)),
        ])),
        pw.SizedBox(width: 12),
        pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text('Eğim – zaman (°)', style: const pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.SizedBox(
            height: 180,
            child: pw.CustomPaint(
              size: const PdfPoint(240, 180),
              painter: (g, s) {
                if (log.length < 2) return;
                final tMax = max(1.0, log.last.t);
                final a = max(10.0, log.map((e) => e.tilt.abs()).reduce(max));
                double y(double v) => s.y / 2 + v / a * (s.y / 2 - 4);
                g.setStrokeColor(PdfColors.grey400);
                g.moveTo(0, s.y / 2);
                g.lineTo(s.x, s.y / 2);
                g.strokePath();
                g.setStrokeColor(_navy);
                g.moveTo(0, y(log.first.tilt));
                for (final e in log.skip(1)) {
                  g.lineTo(e.t / tMax * s.x, y(e.tilt));
                }
                g.strokePath();
              },
            ),
          ),
          pw.Text('Dikey ölçek ±${_n(log.isEmpty ? 10 : max(10.0, log.map((e) => e.tilt.abs()).reduce(max)), 0)}°',
              style: const pw.TextStyle(fontSize: 8)),
        ])),
      ]),
      pw.SizedBox(height: 12),
      pw.Text('Olaylar', style: const pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13)),
      for (final e in ((res['events'] as List?) ?? []).cast<Map>().take(30))
        pw.Text('${_n(((e['t'] as num?) ?? 0) / 1000)} s — ${e['e']}', style: const pw.TextStyle(fontSize: 9)),
      if (((res['events'] as List?) ?? []).isEmpty) pw.Text('Olay yok.', style: const pw.TextStyle(fontSize: 9)),
      pw.SizedBox(height: 12),
      if (notes.isNotEmpty) ...[
        pw.Text('Jüri notları', style: const pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13)),
        for (final n in notes) pw.Text('${n['ts']} — ${n['text']}', style: const pw.TextStyle(fontSize: 9)),
        pw.SizedBox(height: 12),
      ],
      if (fl != null) pw.Text('Ölçek katsayısı: ${_n(fl['k'] as num?, 3)}', style: const pw.TextStyle(fontSize: 9)),
      pw.Text('Kayıt bütünlüğü', style: const pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13)),
      for (final k in files.keys)
        pw.Text('$k SHA-256: ${files[k]}', style: const pw.TextStyle(fontSize: 7)),
      pw.Text('Eşik özeti (cfg_hash): ${res['cfg_hash'] ?? '—'}', style: const pw.TextStyle(fontSize: 7)),
      pw.SizedBox(height: 10),
      pw.Text('Sınırlamalar', style: const pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
      pw.Text(
          '• Telemetri 1 Hz; şarj başlangıç anı ±1 s belirsizdir.\n'
          '• Kutu, üzerindeki işaretçi (ID 6) görünüyorsa izlenir; yoksa jüri gözlemidir. "İnsan müdahalesi olmadan" şartı her zaman jüri gözlemidir.\n'
          '• Karma zinciri değişikliği tespit eder; mutlak güvenlik garantisi değildir.\n'
          '• Zaman bilgisi telefon saatine dayanır.',
          style: const pw.TextStyle(fontSize: 9)),
    ],
  ));

  final out = File('${r.dir.path}/rapor.pdf');
  await out.writeAsBytes(await doc.save());
  return out;
}

/// Ö5 özet raporu (4 deneme).
Future<File> makeO5Pdf(String sid, List<RecRead> runs, Directory dir) async {
  final doc = pw.Document(theme: await _theme());
  final passN = runs.where((r) => r.res['verdict'] == 'gecti').length;
  final anySim = runs.any((r) => r.res['sim'] == true);
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(28),
    build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      _head('Ö5 Özeti'),
      if (anySim) _sim(),
      pw.SizedBox(height: 10),
      pw.Text('Bütünleşik görev ve tekrarlanabilirlik — oturum $sid',
          style: const pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 8),
      pw.TableHelper.fromTextArray(
        headers: ['Deneme', 'Kayıt', 'Süre (s)', 'Sonuç', 'Puan karşılığı'],
        data: [
          for (var i = 0; i < 4; i++)
            if (i < runs.length)
              ['${i + 1}', runs[i].id, _n(runs[i].res['dur_s'] as num?),
               runs[i].res['verdict'] == 'gecti' ? 'GEÇTİ' : 'KALDI',
               runs[i].res['verdict'] == 'gecti' ? '5' : '0']
            else
              ['${i + 1}', '—', '—', 'Yapılmadı', '0'],
        ],
        headerStyle: const pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
        headerDecoration: const pw.BoxDecoration(color: _navy),
      ),
      pw.SizedBox(height: 8),
      pw.Text('Toplam (bilgi amaçlı): ${passN * 5} / 20',
          style: const pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
      pw.Text('Nihai puanı jüri verir. Denemeler silinemez ve seçilemez; her başlatılan deneme kayda geçer.',
          style: const pw.TextStyle(fontSize: 9)),
    ]),
  ));
  final out = File('${dir.path}/o5_$sid.pdf');
  await out.writeAsBytes(await doc.save());
  return out;
}
