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

class _HistState extends State<Hist> {
  late Future<List<RecRead>> f = Recs.all();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Geçmiş Testler')),
      body: FutureBuilder<List<RecRead>>(
        future: f,
        builder: (context, s) {
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          final l = s.data!;
          if (l.isEmpty) return const Center(child: Text('Henüz kayıt yok.'));
          return ListView.separated(
            itemCount: l.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final r = l[i];
              final pass = r.res['verdict'] == 'gecti';
              return ListTile(
                leading: Icon(pass ? Icons.verified : Icons.block, color: pass ? okC : badC),
                title: Text('${r.res['task_ad'] ?? r.res['task'] ?? 'Test'}'
                    '${r.res['sim'] == true ? ' · SİMÜLASYON' : ''}'),
                subtitle: Text('${r.res['t0_utc'] ?? r.id} · ${pass ? 'GEÇTİ' : 'KALDI'}'
                    '${r.res['end'] == 'kesintili' ? ' (kesintili)' : ''}'),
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
                    await Share.shareXFiles(ex, subject: 'ÇDTP test kaydı ${r.id}');
                  },
                ),
                onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => Result(res: r.res))),
              );
            },
          );
        },
      ),
    );
  }
}
