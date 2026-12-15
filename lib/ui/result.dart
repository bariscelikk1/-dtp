import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../core/rec/pdf.dart';
import '../core/rec/rec.dart';

import '../core/geo/hom.dart';
import 'kit.dart';

/// Sonuç ekranı. Hükmü değiştiren hiçbir öğe yoktur (yalnızca gösterim).
class Result extends StatelessWidget {
  final Map<String, dynamic> res;
  const Result({super.key, required this.res});

  @override
  Widget build(BuildContext context) {
    final pass = res['verdict'] == 'gecti';
    final crit = (res['crit'] as List? ?? []).cast<Map>();
    final m = (res['metrics'] as Map?) ?? {};
    final sim = res['sim'] == true;
    final files = (res['files'] as Map?) ?? {};
    String sha(String k) => (files[k] as String?)?.substring(0, 12) ?? '—';
    P? p(dynamic j) => j == null ? null : P.fromJson(j as Map);
    final dur = (res['dur_s'] as num?)?.toDouble() ?? 0;
    return Scaffold(
      appBar: AppBar(title: Text('Sonuç · ${res['task_ad'] ?? ''}')),
      body: Column(children: [
        if (sim) const Sim(),
        Expanded(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Center(child: Verdict(pass)),
            const SizedBox(height: 8),
            Center(child: Text(res['why']?.toString() ?? '', textAlign: TextAlign.center)),
            const SizedBox(height: 16),
            Wrap(spacing: 24, runSpacing: 12, children: [
              Big('Süre', dur.toStringAsFixed(1).replaceAll('.', ','), unit: 's'),
              Big('Net mesafe', ((m['net_cm'] as num?) ?? 0).toStringAsFixed(1).replaceAll('.', ','), unit: 'cm'),
              Big('Yol', ((m['yol_cm'] as num?) ?? 0).toStringAsFixed(1).replaceAll('.', ','), unit: 'cm'),
              Big('Bitiş', {'manual': 'Elle', 'auto': 'Otomatik', 'timeout': 'Süre doldu'}[res['end']] ?? '${res['end']}', size: 22),
            ]),
            const SizedBox(height: 16),
            Text('Ölçütler', style: Theme.of(context).textTheme.titleMedium),
            for (final c in crit)
              ListTile(
                leading: Icon(c['ok'] == true ? Icons.check_circle : Icons.cancel,
                    color: c['ok'] == true ? okC : badC),
                title: Text('${c['ad']}'),
                subtitle: Text('Ölçülen: ${c['deger']} · Eşik: ${c['esik']}'
                    '${(c['not'] ?? '').toString().isNotEmpty ? '\n${c['not']}' : ''}'),
              ),
            const ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('Kutu durumu'),
              subtitle: Text('Otomatik doğrulanmadı (jüri gözlemi).'),
            ),
            const SizedBox(height: 8),
            Text('Olaylar', style: Theme.of(context).textTheme.titleMedium),
            ..._events(res['events']),
            if (p(m['baslangic']) != null && p(m['son']) != null) ...[
              const SizedBox(height: 8),
              Text('İz', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              MapView(
                w: ((res['calib']?['floor']?['w']) as num?)?.toDouble() ?? 200,
                d: ((res['calib']?['floor']?['d']) as num?)?.toDouble() ?? 150,
                trail: [p(m['baslangic'])!, p(m['son'])!],
                pos: p(m['son']),
              ),
            ],
            const SizedBox(height: 16),
            Text('Kayıt', style: Theme.of(context).textTheme.titleMedium),
            Text('Kimlik: ${res['id']}\n'
                'log.csv SHA-256: ${sha('log.csv')}…\n'
                'video.mp4 SHA-256: ${sha('video.mp4')}…\n'
                'Eşik özeti (cfg_hash): ${(res['cfg_hash'] as String?)?.substring(0, 12) ?? '—'}…\n'
                'Kayıt mühürlendi; sonradan değiştirilirse "Kayıtları Doğrula" yakalar.'),
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(
                icon: const Icon(Icons.picture_as_pdf),
                label: const Text('PDF rapor'),
                onPressed: () async {
                  final r = await Recs.byId('${res['id']}');
                  if (r == null) return;
                  final f = await makePdf(r);
                  await Share.shareXFiles([XFile(f.path)], subject: 'ÇDTP test raporu ${r.id}');
                },
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.edit_note),
                label: const Text('Jüri notu ekle'),
                onPressed: () => _note(context),
              ),
              FilledButton.tonal(onPressed: () => Navigator.pop(context), child: const Text('Tamam')),
            ]),
          ]),
        ),
      ]),
    );
  }

  /// Test sırasında kaydedilen olaylar (telefon kımıldadı, kopma, izleme
  /// kaybı vb.); salt gösterim, hükmü etkilemez.
  List<Widget> _events(dynamic raw) {
    final l = (raw as List? ?? []).cast<Map>();
    if (l.isEmpty) return [const ListTile(dense: true, title: Text('Olay yok.'))];
    String tr(String e) {
      if (e.startsWith('kopma_')) {
        final p = e.split('_');
        final why = p.length > 1 ? p[1] : '?';
        final ms = p.length > 2 ? p[2].replaceAll('ms', '') : '?';
        return '${(why == 'kesilme') ? 'Bağlantı kesildi' : 'Telemetri boşluğu'} '
            '(${(int.tryParse(ms) ?? 0) / 1000} s)';
      }
      return const {
            'telefon_kimildadi': 'Telefon kımıldadı',
            'izleme_kaybi': 'Kamera izleme kaybı (> 1 s)',
            'kayit_basladi': 'Video kaydı başladı',
            'kayit_baslamadi': 'Video kaydı başlatılamadı',
          }[e] ??
          e;
    }

    return l.map((e) {
      final t = ((e['t'] as num?) ?? 0) / 1000;
      return ListTile(
        dense: true,
        leading: const Icon(Icons.bolt, size: 18),
        title: Text(tr('${e['e']}')),
        trailing: Text('${t.toStringAsFixed(1).replaceAll('.', ',')} s'),
      );
    }).toList();
  }

  /// Jüri notu / kronometre değeri: zincire ek girdi olarak eklenir,
  /// hükmü ve orijinal kaydı değiştirmez.
  Future<void> _note(BuildContext context) async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Jüri notu'),
        content: TextField(
          controller: c,
          maxLines: 3,
          decoration: const InputDecoration(
              hintText: 'Ör. Kronometre: 31,2 s. Not hükmü değiştirmez.'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Ekle')),
        ],
      ),
    );
    if (ok != true || c.text.trim().isEmpty) return;
    await (await Recs.ledger()).add('note', '${res['id']}', {}, text: c.text.trim());
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Not zincire eklendi (hüküm değişmedi).')));
    }
  }
}
