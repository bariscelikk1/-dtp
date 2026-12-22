import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../core/rec/pdf.dart';
import '../core/rec/rec.dart';
import 'kit.dart';
import 'result.dart';

/// Geçmiş testler (salt okunur: silme / düzenleme yok).
class Hist extends StatefulWidget {
  const Hist({super.key});
  @override
  State<Hist> createState() => _HistState();
}

enum _Filt { hepsi, gecti, kaldi }

class _HistState extends State<Hist> {
  late Future<List<RecRead>> f = Recs.all();
  _Filt filt = _Filt.hepsi;
  bool simDahil = true;
  Map<String, String?>? chk; // kayıt → hata (null = sağlam)

  @override
  void initState() {
    super.initState();
    Recs.check().then((m) {
      if (mounted) setState(() => chk = m);
    }).catchError((Object _) {});
  }

  String _when(RecRead r) {
    final t = DateTime.tryParse('${r.res['t0_utc']}')?.toLocal();
    if (t == null) return r.id;
    String n(int v) => v.toString().padLeft(2, '0');
    return '${n(t.day)}.${n(t.month)}.${t.year} ${n(t.hour)}:${n(t.minute)}';
  }

  String _seal(RecRead r) => chk == null
      ? 'Doğrulanıyor…'
      : chk!.containsKey(r.id) && chk![r.id] == null ? '🔒 Kayıt sağlam' : '⚠ KAYIT BOZUK';

  List<RecRead> _apply(List<RecRead> l) => l.where((r) {
        final pass = r.res['verdict'] == 'gecti';
        if (filt == _Filt.gecti && !pass) return false;
        if (filt == _Filt.kaldi && pass) return false;
        if (!simDahil && r.res['sim'] == true) return false;
        return true;
      }).toList();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Geçmiş Testler')),
      body: FutureBuilder<List<RecRead>>(
        future: f,
        builder: (context, s) {
          if (!s.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final all = s.data!;
          if (all.isEmpty) return const Center(child: Text('Henüz kayıt yok.'));
          final l = _apply(all);
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SegmentedButton<_Filt>(
                      segments: const [
                        ButtonSegment(value: _Filt.hepsi, label: Text('Tümü')),
                        ButtonSegment(value: _Filt.gecti, label: Text('Geçti')),
                        ButtonSegment(value: _Filt.kaldi, label: Text('Kaldı')),
                      ],
                      selected: {filt},
                      onSelectionChanged: (v) => setState(() => filt = v.first),
                    ),
                    FilterChip(
                      label: const Text('Simülasyon dahil'),
                      selected: simDahil,
                      onSelected: (v) => setState(() => simDahil = v),
                    ),
                  ]),
            ),
            Expanded(
              child: l.isEmpty
                  ? const Center(child: Text('Bu filtreyle eşleşen kayıt yok.'))
                  : ListView.separated(
                      itemCount: l.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final r = l[i];
                        final pass = r.res['verdict'] == 'gecti';
                        return ListTile(
                          leading: Icon(pass ? Icons.verified : Icons.block,
                              color: pass ? okC : badC),
                          title: Text(
                              '${r.res['task_ad'] ?? r.res['task'] ?? 'Test'}'
                              '${r.res['sim'] == true ? ' · SİMÜLASYON' : ''}'),
                          subtitle: Text(
                              '${_when(r)} · ${pass ? 'GEÇTİ' : 'KALDI'}'
                              '${r.res['end'] == 'kesintili' ? ' (kesintili)' : ''}'
                              '${r.res['approx'] == true ? ' · yaklaşık' : ''}\n${_seal(r)}'),
                          isThreeLine: true,
                          trailing: IconButton(
                            icon: const Icon(Icons.ios_share),
                            tooltip: 'Paylaş',
                            onPressed: () async {
                              final pdf = await makePdf(r);
                              final files = [pdf, r.json, r.log, r.video];
                              final ex = <XFile>[];
                              for (final f in files) {
                                if (await f.exists()) ex.add(XFile(f.path));
                              }
                              await Share.shareXFiles(ex,
                                  subject: 'ÇDTP test kaydı ${r.id}');
                            },
                          ),
                          onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                  builder: (_) => Result(res: r.res))),
                        );
                      },
                    ),
            ),
          ]);
        },
      ),
    );
  }
}
