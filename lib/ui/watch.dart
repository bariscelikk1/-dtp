import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/geo/hom.dart';
import '../core/geo/trk.dart';
import '../core/judge/judge.dart' show f1;
import '../core/st.dart';
import '../main.dart';
import 'cam.dart';
import 'kit.dart';
import 'setup.dart';

/// Test başlatmadan takip: robot bağlantısı gerekmez, kayıt tutulmaz.
class Watch extends StatefulWidget {
  const Watch({super.key});
  @override
  State<Watch> createState() => _WatchState();
}

class _WatchState extends State<Watch> {
  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    st.startLive();
    Permission.camera.request().then((s) {
      if (s.isGranted) st.openCam();
    });
  }

  @override
  void dispose() {
    st.stopLive();
    WakelockPlus.disable();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Canlı Takip')),
        body: ListenableBuilder(
          listenable: st,
          builder: (context, _) => Column(children: [
            if (st.camSim) const Sim(),
            Expanded(
              child: ListView(padding: const EdgeInsets.all(12), children: [
                const CamView(),
                const SizedBox(height: 12),
                _ids(),
                const SizedBox(height: 12),
                if (st.floor == null && !st.camSim) _need(context) else ..._info(),
              ]),
            ),
          ]),
        ),
      );

  Widget _ids() {
    final s = st.camSim ? {0, 1, 2, 3, 4, 6} : st.seenIds;
    const ad = {0: 'ID 0 robot', 6: 'ID 6 kutu'};
    return Wrap(spacing: 6, runSpacing: 6, children: [
      for (final i in const [0, 1, 2, 3, 4, 6]) Tag(ad[i] ?? 'ID $i', s.contains(i) ? true : null),
    ]);
  }

  Widget _need(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('İşaretler tanınıyor. Konum, yön ve mesafe için önce zemini kurun: '
                '4 köşeyi yere dizin, aralarını ölçüp Kurulum ekranına yazın.'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute<void>(builder: (_) => const Setup())),
              child: const Text('Kuruluma git'),
            ),
          ]),
        ),
      );

  List<Widget> _info() {
    final t = st.trk, f = st.camSim ? St.simFloor : st.floor!;
    final on = st.camSim || st.robotMark != null, sh = st.shift;
    final p = t.pos == null ? null : t.pos! + sh;
    final net = st.trail.length < 2 || t.pos == null ? 0.0 : (t.pos! - st.trail.first).len;
    return [
      Wrap(spacing: 6, runSpacing: 6, children: [
        Tag(on ? mvTr(t.mv) : 'Robot görünmüyor', on ? true : false),
        if (on && t.dir != Dir.none) Tag('Yön: ${dirTr(t.dir)}', true),
        if (st.boxSeen) const Tag('Kutu görünüyor', true),
        if (!st.camSim && st.phoneMoved) const Tag('Telefon kımıldadı, zemini yeniden kurun', false),
        if (!st.camSim && !f.cal && !f.approx) const Tag('Ölçek ayarlanmadı: mesafe büyük çıkabilir', null),
        if (!st.camSim && f.approx) const Tag('Yaklaşık ölçüm', null),
      ]),
      const SizedBox(height: 12),
      Wrap(spacing: 28, runSpacing: 10, children: [
        Big('Başlangıçtan uzaklık', f1(net), unit: 'cm', size: 36),
        Big('Gidilen yol', f1(st.livePath), unit: 'cm'),
        Big('Konum (sağa, ileri)', p == null ? '—' : '${p.x.round()}, ${p.y.round()}', unit: 'cm'),
        Big('Yön açısı', t.yaw == null ? '—' : '${(t.yaw! + 360).round() % 360}', unit: '°'),
      ]),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        OutlinedButton.icon(
          onPressed: st.clearLive,
          icon: const Icon(Icons.restart_alt),
          label: const Text('İzi sıfırla'),
        ),
        if (!st.camSim)
          OutlinedButton.icon(
            onPressed: () => st.setFront((f.front + 90) % 360),
            icon: const Icon(Icons.rotate_left),
            label: const Text('Oku çevir'),
          ),
      ]),
      const SizedBox(height: 4),
      if (!st.camSim) const Text('Ok robotun önünü göstermiyorsa "Oku çevir"e basın.'),
      const SizedBox(height: 12),
      MapView(w: f.w, d: f.d, trail: [for (final q in st.trail) q + sh], pos: p, yaw: t.yaw),
    ];
  }
}
