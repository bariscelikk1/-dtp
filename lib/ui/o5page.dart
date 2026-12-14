import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../core/o5.dart';
import '../core/rec/pdf.dart';
import '../core/rec/rec.dart';
import 'kit.dart';

/// Ö5 oturumları: bütünleşik görevin 4 bağımsız denemesi.
class O5Page extends StatefulWidget {
  const O5Page({super.key});
  @override
  State<O5Page> createState() => _O5State();
}

class _O5State extends State<O5Page> {
  late Future<(List<O5>, List<RecRead>)> f = _load();

  Future<(List<O5>, List<RecRead>)> _load() async =>
      ((await O5Store.all()).reversed.toList(), await Recs.all());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ö5 — 4 Bağımsız Deneme')),
      body: FutureBuilder(
        future: f,
        builder: (context, s) {
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          final (sessions, recs) = s.data!;
          if (sessions.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Henüz Ö5 oturumu yok.\nTest Başlat → Bütünleşik Görev → '
                    '"Ö5 oturumuna say" açıkken yapılan denemeler burada toplanır.',
                    textAlign: TextAlign.center),
              ),
            );
          }
          return ListView(padding: const EdgeInsets.all(12), children: [
            for (final o in sessions) _card(o, recs),
          ]);
        },
      ),
    );
  }

  Widget _card(O5 o, List<RecRead> recs) {
    final runs = o.ids
        .map((id) => recs.where((r) => r.id == id).firstOrNull)
        .whereType<RecRead>()
        .toList();
    final pass = runs.where((r) => r.res['verdict'] == 'gecti').length;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('Oturum ${o.sid}',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
            Tag('${o.ids.length}/4 deneme', o.full ? true : null),
          ]),
          const SizedBox(height: 8),
          Table(
            columnWidths: const {0: FixedColumnWidth(60)},
            children: [
              const TableRow(children: [
                Text('No', style: TextStyle(fontWeight: FontWeight.w700)),
                Text('Süre', style: TextStyle(fontWeight: FontWeight.w700)),
                Text('Sonuç', style: TextStyle(fontWeight: FontWeight.w700)),
                Text('Puan', style: TextStyle(fontWeight: FontWeight.w700)),
              ]),
              for (var i = 0; i < 4; i++)
                TableRow(children: [
                  Text('${i + 1}'),
                  Text(i < runs.length
                      ? '${((runs[i].res['dur_s'] as num?) ?? 0).toStringAsFixed(1).replaceAll('.', ',')} s'
                      : '—'),
                  Text(i < runs.length
                      ? (runs[i].res['verdict'] == 'gecti' ? 'GEÇTİ' : 'KALDI')
                      : 'Yapılmadı'),
                  Text(i < runs.length && runs[i].res['verdict'] == 'gecti' ? '5' : '0'),
                ]),
            ],
          ),
          const SizedBox(height: 8),
          Text('Toplam (bilgi amaçlı): ${pass * 5} / 20 · nihai puanı jüri verir',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.picture_as_pdf),
            label: const Text('Özet PDF'),
            onPressed: () async {
              final file = await makeO5Pdf(o.sid, runs, await Recs.root());
              await Share.shareXFiles([XFile(file.path)], subject: 'ÇDTP Ö5 özeti ${o.sid}');
            },
          ),
        ]),
      ),
    );
  }
}
