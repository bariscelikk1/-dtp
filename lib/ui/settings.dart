import 'package:flutter/material.dart';

import '../core/cfg.dart';
import '../core/judge/judge.dart' show f1;
import '../core/rec/rec.dart';
import '../main.dart';
import 'kit.dart';

/// Ayarlar: eşikler (test sırasında kilitli), doğrulama, sürüm.
class Settings extends StatefulWidget {
  const Settings({super.key});
  @override
  State<Settings> createState() => _SetState();
}

class _SetState extends State<Settings> {
  String? chain;

  Widget _num(String label, double v, void Function(double) on, {String unit = ''}) {
    final locked = st.run != null;
    return ListTile(
      title: Text(label),
      trailing: SizedBox(
        width: 140,
        child: TextFormField(
          key: ObjectKey(st.cfg), // varsayılana dönünce alan yenilensin
          enabled: !locked,
          initialValue: f1(v),
          textAlign: TextAlign.right,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(suffixText: unit, isDense: true,
              prefixIcon: locked ? const Icon(Icons.lock, size: 16) : null),
          onChanged: (s) {
            final x = double.tryParse(s.replaceAll(',', '.'));
            if (x != null) {
              on(x);
              st.saveCfg();
            }
          },
        ),
      ),
    );
  }

  Widget _h(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(t, style: Theme.of(context).textTheme.titleMedium),
      );

  @override
  Widget build(BuildContext context) {
    final c = st.cfg;
    return Scaffold(
      appBar: AppBar(title: const Text('Ayarlar')),
      body: ListView(children: [
        if (st.run != null)
          const Padding(padding: EdgeInsets.all(12),
              child: Tag('Test sürüyor: eşikler kilitli', null)),
        _h('Genel'),
        ListenableBuilder(
          listenable: st,
          builder: (_, __) => SwitchListTile(
            title: const Text('Simülasyon modu'),
            subtitle: Text(st.simOn
                ? 'Robot ve kamera sahte; kayıtlar SİMÜLASYON damgalı'
                : 'Kapalı: gerçek robot ve kamera'),
            value: st.simOn,
            onChanged: st.busy ? null : st.setSim,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: ValueListenableBuilder(
            valueListenable: st.mode,
            builder: (_, m, __) => SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('Sistem')),
                ButtonSegment(value: ThemeMode.light, label: Text('Açık')),
                ButtonSegment(value: ThemeMode.dark, label: Text('Koyu')),
              ],
              selected: {m},
              onSelectionChanged: (v) => st.setMode(v.first),
            ),
          ),
        ),
        _h('Robot ve işaretçi'),
        _num('Robot işaretçisi yüksekliği (bilgi)', c.markH, (x) => c.markH = x, unit: 'cm'),
        _num('Robot işaretçisi boyu', c.robotMark, (x) => c.robotMark = x, unit: 'cm'),
        _num('Kutu en çok kayma', c.boxMax, (x) => c.boxMax = x, unit: 'cm'),
        _num('Kutu görünmezlik sınırı', c.boxLostS, (x) => c.boxLostS = x, unit: 's'),
        _h('Statik Denge'),
        _num('Süre', c.statS, (x) => c.statS = x, unit: 's'),
        _num('İzin verilen kayma', c.driftMax, (x) => c.driftMax = x, unit: 'cm'),
        _h('Robot Yönlendirmesi'),
        _num('En az mesafe', c.dMin, (x) => c.dMin = x, unit: 'cm'),
        _num('En çok mesafe', c.dMax, (x) => c.dMax = x, unit: 'cm'),
        _num('Yön toleransı', c.dirTol, (x) => c.dirTol = x, unit: '°'),
        _num('Durunca bitir', c.stopHold, (x) => c.stopHold = x, unit: 's'),
        _num('Zaman aşımı', c.yonTimeout, (x) => c.yonTimeout = x, unit: 's'),
        SwitchListTile(
          title: const Text('Hükümde yol uzunluğunu kullan'),
          subtitle: const Text('Kapalı: başlangıç–son net mesafe'),
          value: c.usePath,
          onChanged: st.run != null ? null : (v) => setState(() { c.usePath = v; st.saveCfg(); }),
        ),
        _h('Şarj'),
        _num('Şarj başlama penceresi', c.chgWin, (x) => c.chgWin = x, unit: 's'),
        _num('Konum toleransı', c.dockPos, (x) => c.dockPos = x, unit: 'cm'),
        _num('Yön toleransı', c.dockYaw, (x) => c.dockYaw = x, unit: '°'),
        _num('Eğim toleransı', c.dockTilt, (x) => c.dockTilt = x, unit: '°'),
        _num('Zaman aşımı', c.sarjTimeout, (x) => c.sarjTimeout = x, unit: 's'),
        _h('Bütünleşik Görev'),
        _num('Başta bekleme (bilgi)', c.waitStart, (x) => c.waitStart = x, unit: 's'),
        _num('Hedefte bekleme', c.waitGoal, (x) => c.waitGoal = x, unit: 's'),
        _num('Zaman aşımı', c.butTimeout, (x) => c.butTimeout = x, unit: 's'),
        _h('Hareket sınıflandırma'),
        _num('Hareket eşiği', c.spdOn, (x) => c.spdOn = x, unit: 'cm/s'),
        _num('Dönüş eşiği', c.omOn, (x) => c.omOn = x, unit: '°/s'),
        _num('Toparlanma eğimi', c.recOn, (x) => c.recOn = x, unit: '°'),
        _num('Düşme eğimi', c.fallTilt, (x) => c.fallTilt = x, unit: '°'),
        _num('Kopma sayılan boşluk', c.gapS, (x) => c.gapS = x, unit: 's'),
        _h('Kayıtlar'),
        ListTile(
          leading: const Icon(Icons.verified_user),
          title: const Text('Kayıtları Doğrula'),
          subtitle: Text(chain ?? 'Karma zincirini ve dosya özetlerini yeniden hesaplar'),
          onTap: () async {
            setState(() => chain = 'Doğrulanıyor…');
            final e = await Recs.verify();
            if (mounted) setState(() => chain = e == null ? '✓ Tüm kayıtlar sağlam' : '✗ $e');
          },
        ),
        ListTile(
          leading: const Icon(Icons.restore),
          title: const Text('Eşikleri varsayılana döndür'),
          enabled: st.run == null,
          onTap: () async {
            st.cfg = Cfg();
            await st.saveCfg();
            setState(() {});
          },
        ),
        const ListTile(
          title: Text('Sürüm'),
          subtitle: Text('ÇDTP Değerlendirici 0.1.0 · YTÜ ÇDTP Grup 83 · Modül D'),
        ),
      ]),
    );
  }
}
