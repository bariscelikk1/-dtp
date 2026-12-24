import 'package:flutter/material.dart';

import '../core/ble/tel.dart';
import '../main.dart';
import 'conn.dart';
import 'drive.dart';
import 'hist.dart';
import 'kit.dart';
import 'o5page.dart';
import 'settings.dart';
import 'setup.dart';
import 'tasks.dart';
import 'watch.dart';

class Home extends StatelessWidget {
  const Home({super.key});

  void _go(BuildContext c, Widget w) =>
      Navigator.of(c).push(MaterialPageRoute(builder: (_) => w));

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final h = st.hub;
        return Scaffold(
          appBar: AppBar(
            title: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ÇDTP Değerlendirici', style: TextStyle(fontWeight: FontWeight.w700)),
                Text('YTÜ ÇDTP — Hasta Destek Robotu · Modül D · Grup 83',
                    style: TextStyle(fontSize: 12, color: Colors.white70)),
              ],
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.settings),
                tooltip: 'Ayarlar',
                onPressed: () => _go(context, const Settings()),
              ),
            ],
          ),
          body: Column(children: [
            if (h.sim || st.camSim) const Sim(),
            Expanded(
              child: ListView(padding: const EdgeInsets.all(16), children: [
                Wrap(spacing: 8, runSpacing: 8, children: [
                  Tag('Robot: ${connTr(h.conn)}', h.conn == Conn.on ? true : (h.conn == Conn.off ? false : null)),
                  Tag(st.camErr != null ? 'Kamera: hata' : 'Kamera: ${st.cam.ready ? "hazır" : "bekleniyor"}',
                      st.camErr != null ? false : (st.cam.ready ? true : null)),
                  Tag(st.setupOk ? 'Kurulum tamam' : 'Kurulum gerekli', st.setupOk ? true : null),
                  if (st.dock != null) const Tag('Şarj konumu öğretildi', true),
                ]),
                if (st.camErr != null) ...[
                  const SizedBox(height: 8),
                  Text(st.camErr!, style: const TextStyle(color: badC)),
                ],
                const SizedBox(height: 20),
                _btn(context, Icons.play_circle_fill, 'Test Başlat',
                    'Görev seç, ön koşulları kontrol et, testi çalıştır', const Tasks(), main: true),
                _btn(context, Icons.sports_esports, 'Kumanda',
                    'Robota Wi-Fi ile bağlan, motorları aç, sür, durdur', const Drive()),
                _btn(context, Icons.my_location, 'Canlı Takip',
                    'Robotu kamerayla izle: konum, yön, mesafe. Test ve bağlantı gerekmez', const Watch()),
                _btn(context, Icons.bluetooth, 'Robot Bağlantısı',
                    'Tarama, bağlanma, canlı şarj ve eğim, simülasyon', const ConnPage()),
                _btn(context, Icons.tune, 'Kurulum',
                    'Telefon sabitleme, zemin işaretçileri, ölçek, şarj konumu', const Setup()),
                _btn(context, Icons.history, 'Geçmiş Testler',
                    'Mühürlü kayıtlar ve sonuçlar', const Hist()),
                _btn(context, Icons.looks_4, 'Ö5 Oturumları',
                    'Bütünleşik görevin 4 bağımsız denemesi ve özet', const O5Page()),
              ]),
            ),
          ]),
        );
      },
    );
  }

  Widget _btn(BuildContext c, IconData i, String t, String s, Widget w, {bool main = false}) {
    final cs = Theme.of(c).colorScheme;
    return Card(
      color: main ? cs.primaryContainer : null,
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        leading: Icon(i, size: 36, color: main ? cs.primary : null),
        title: Text(t, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        subtitle: Text(s),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _go(c, w),
      ),
    );
  }
}
