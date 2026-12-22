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

  /// [lo]–[hi] dışı değer kaydedilmez. Şartnamedeki eşikler gevşetilemez.
  Widget _num(String label, double v, void Function(double) on,
          {String unit = '', double lo = 0.1, double hi = 999}) =>
      ListTile(
        title: Text(label),
        trailing: SizedBox(
          width: 140,
          child: NumBox(
              key: ObjectKey(st.cfg), v: v, unit: unit, lo: lo, hi: hi, locked: st.busy,
              on: (x) => setState(() {
                    on(x);
                    st.saveCfg();
                  })),
        ),
      );

  Widget _h(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(t, style: Theme.of(context).textTheme.titleMedium),
      );

  @override
  Widget build(BuildContext context) {
    final c = st.cfg;
    return PopScope(
      // geri çıkarken yazılmakta olan değer de kaydedilsin
      onPopInvokedWithResult: (_, __) => FocusManager.instance.primaryFocus?.unfocus(),
      child: Scaffold(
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
        _num('Robot işaretçisi yüksekliği (bilgi)', c.markH, (x) => c.markH = x, unit: 'cm', lo: 0, hi: 150),
        _num('Robot işaretçisi boyu', c.robotMark, (x) => c.robotMark = x, unit: 'cm', lo: 2, hi: 30),
        _num('Kutu işaretçisi robotunkinden ne kadar yüksekte', c.boxDh, (x) => c.boxDh = x, unit: 'cm', lo: -30, hi: 30),
        _num('Kutu en çok kayma', c.boxMax, (x) => c.boxMax = x, unit: 'cm', lo: 2, hi: 15),
        _num('Kutu görünmezlik sınırı', c.boxLostS, (x) => c.boxLostS = x, unit: 's', lo: 1, hi: 5),
        _h('Statik Denge'),
        _num('Süre', c.statS, (x) => c.statS = x, unit: 's', lo: 30, hi: 300),
        _num('İzin verilen kayma', c.driftMax, (x) => c.driftMax = x, unit: 'cm', lo: 1, hi: 100),
        _h('Robot Yönlendirmesi'),
        _num('En az mesafe', c.dMin, (x) => c.dMin = x, unit: 'cm', lo: 80, hi: c.dMax - 1),
        _num('En çok mesafe', c.dMax, (x) => c.dMax = x, unit: 'cm', lo: c.dMin + 1, hi: 120),
        _num('Yön toleransı', c.dirTol, (x) => c.dirTol = x, unit: '°', lo: 1, hi: 45),
        _num('Durunca bitir', c.stopHold, (x) => c.stopHold = x, unit: 's', lo: 1, hi: 30),
        _num('Zaman aşımı', c.yonTimeout, (x) => c.yonTimeout = x, unit: 's', lo: 10, hi: 900),
        SwitchListTile(
          title: const Text('Hükümde yol uzunluğunu kullan'),
          subtitle: const Text('Kapalı: başlangıç–son net mesafe'),
          value: c.usePath,
          onChanged: st.run != null ? null : (v) => setState(() { c.usePath = v; st.saveCfg(); }),
        ),
        _h('Şarj'),
        _num('Şarj başlama penceresi', c.chgWin, (x) => c.chgWin = x, unit: 's', lo: 1, hi: 5),
        _num('Konum toleransı', c.dockPos, (x) => c.dockPos = x, unit: 'cm', lo: 1, hi: 20),
        _num('Yön toleransı', c.dockYaw, (x) => c.dockYaw = x, unit: '°', lo: 1, hi: 45),
        _num('Eğim toleransı', c.dockTilt, (x) => c.dockTilt = x, unit: '°', lo: 1, hi: 20),
        _num('Zaman aşımı', c.sarjTimeout, (x) => c.sarjTimeout = x, unit: 's', lo: 10, hi: 900),
        _h('Bütünleşik Görev'),
        _num('Başta bekleme (bilgi)', c.waitStart, (x) => c.waitStart = x, unit: 's', lo: 0, hi: 60),
        _num('Hedefte bekleme', c.waitGoal, (x) => c.waitGoal = x, unit: 's', lo: 5, hi: 60),
        _num('Zaman aşımı', c.butTimeout, (x) => c.butTimeout = x, unit: 's', lo: 10, hi: 900),
        _h('Hareket sınıflandırma'),
        _num('Hareket eşiği', c.spdOn, (x) => c.spdOn = x, unit: 'cm/s', lo: c.spdOff, hi: 50),
        _num('Dönüş eşiği', c.omOn, (x) => c.omOn = x, unit: '°/s', lo: c.omOff, hi: 90),
        _num('Toparlanma eğimi', c.recOn, (x) => c.recOn = x, unit: '°', lo: c.recOff, hi: 29),
        _num('Düşme eğimi', c.fallTilt, (x) => c.fallTilt = x, unit: '°', lo: 10, hi: 60),
        _num('Kopma sayılan boşluk', c.gapS, (x) => c.gapS = x, unit: 's', lo: 1.2, hi: 2),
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
      ),
    );
  }
}

/// Sayı alanı: yazarken değil, bitince (Tamam ya da başka yere dokununca) kaydeder.
class NumBox extends StatefulWidget {
  final double v, lo, hi;
  final String unit;
  final bool locked;
  final void Function(double) on;
  const NumBox({super.key, required this.v, required this.unit, required this.lo,
      required this.hi, required this.locked, required this.on});
  @override
  State<NumBox> createState() => _NumBoxState();
}

class _NumBoxState extends State<NumBox> {
  late final c = TextEditingController(text: f1(widget.v));
  final f = FocusNode();
  String? err;

  @override
  void initState() {
    super.initState();
    f.addListener(() {
      if (!f.hasFocus) _save();
    });
  }

  @override
  void dispose() {
    c.dispose();
    f.dispose();
    super.dispose();
  }

  void _save() {
    if (!mounted || widget.locked) return;
    final x = double.tryParse(c.text.trim().replaceAll(',', '.'));
    if (x == null || x < widget.lo || x > widget.hi) {
      c.text = f1(widget.v);
      setState(() => err = '${f1(widget.lo)}–${f1(widget.hi)} olmalı');
      return;
    }
    setState(() => err = null);
    if (x != widget.v) widget.on(x);
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: c,
        focusNode: f,
        enabled: !widget.locked,
        textAlign: TextAlign.right,
        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
        textInputAction: TextInputAction.done,
        onTapOutside: (_) => f.unfocus(),
        decoration: InputDecoration(
            suffixText: widget.unit, isDense: true, errorText: err,
            prefixIcon: widget.locked ? const Icon(Icons.lock, size: 16) : null),
      );
}
