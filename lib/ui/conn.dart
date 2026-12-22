import 'dart:io';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/ble/ble_tel.dart';
import '../core/ble/sim_tel.dart';
import '../core/ble/tel.dart';
import '../core/ble/wifi_tel.dart';
import '../core/judge/judge.dart' show f1;
import '../main.dart';
import 'kit.dart';

class ConnPage extends StatefulWidget {
  const ConnPage({super.key});
  @override
  State<ConnPage> createState() => _ConnState();
}

class _ConnState extends State<ConnPage> {
  Scn scn = Scn.normal;
  String? err;
  static String host = 'robot.local'; // uygulama açıkken hatırlanır

  Future<bool> _perm() async {
    final req = <Permission>[
      if (Platform.isAndroid) ...[
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.locationWhenInUse,
      ],
      if (Platform.isIOS) Permission.bluetooth,
    ];
    final r = await req.request();
    // konum yalnız Android ≤11 için; yeni sürümlerde manifestte yok, reddi önemsiz
    final ok = r.entries
        .where((e) => e.key != Permission.locationWhenInUse)
        .every((e) => e.value.isGranted || e.value.isLimited);
    if (!ok) {
      setState(() => err = 'Bluetooth izni verilmedi. Ayarlar > Uygulamalar > '
          'ÇDTP Değerlendirici > İzinler kısmından açabilirsiniz.');
    }
    return ok;
  }

  Future<void> _scan() async {
    setState(() => err = null);
    if (!await _perm()) return;
    try {
      await Scan.start();
    } catch (e) {
      setState(() => err = 'Tarama başlatılamadı: Bluetooth açık mı? ($e)');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final h = st.hub;
        final t = h.last;
        final stale = !h.fresh;
        return Scaffold(
          appBar: AppBar(title: const Text('Robot Bağlantısı')),
          body: Column(children: [
            if (h.sim) const Sim(),
            Expanded(
              child: ListView(padding: const EdgeInsets.all(16), children: [
                Wrap(spacing: 8, runSpacing: 8, children: [
                  Tag(connTr(h.conn), h.conn == Conn.on ? true : (h.conn == Conn.off ? false : null)),
                  Tag('Ölçülen hız: ${f1(h.hz)} Hz', h.hz >= 0.9 && h.hz <= 1.1 ? true : (h.n < 3 ? null : false)),
                  if (stale && t != null) const Tag('Veri eski (> 2 s)', null),
                ]),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Wrap(spacing: 28, runSpacing: 16, children: [
                      Big('Şarj', t?.bat == null ? '—' : '${t!.bat}', unit: '%'),
                      Big('Şarj oluyor', t?.chg == null ? '—' : (t!.chg! ? 'Evet' : 'Hayır'),
                          color: t?.chg == true ? okC : null),
                      Big('Eğim', t == null ? '—' : f1(t.tilt), unit: '°'),
                      Big('Gerilim', t?.v == null ? '—' : f1(t!.v!), unit: 'V'),
                      Big('Mod', t == null ? '—' : t.mode, size: 22),
                      Big('Paket', '${h.n}', size: 22),
                      Big('Bozuk / kayıp', '${h.bad} / ${h.lost}', size: 22),
                    ]),
                  ),
                ),
                const SizedBox(height: 16),
                Text('Gerçek robot (Wi-Fi)', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                TextFormField(
                  initialValue: host,
                  autocorrect: false,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(labelText: 'Robot adresi (robot.local veya IP)'),
                  onChanged: (v) => host = v.trim(),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                    onPressed: () {
                      if (host.isNotEmpty) st.useSrc(WifiTel(host));
                    },
                    icon: const Icon(Icons.wifi),
                    label: const Text('Wi-Fi ile bağlan')),
                const Divider(height: 32),
                Text('Gerçek robot (Bluetooth)', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Row(children: [
                  FilledButton.icon(
                      onPressed: _scan, icon: const Icon(Icons.search), label: const Text('Robotu tara')),
                  const SizedBox(width: 8),
                  OutlinedButton(onPressed: () => st.hub.drop(), child: const Text('Bağlantıyı kes')),
                ]),
                if (err != null) Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(err!, style: const TextStyle(color: badC))),
                StreamBuilder<List<Found>>(
                  stream: Scan.results(),
                  builder: (_, s) {
                    final l = s.data ?? [];
                    if (l.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.all(8),
                        child: Text('Henüz robot bulunmadı. Robotun açık ve yayın yapıyor olması gerekir.'),
                      );
                    }
                    return Column(
                      children: l
                          .map((f) => ListTile(
                                leading: const Icon(Icons.smart_toy),
                                title: Text(f.name.isEmpty ? '(adsız)' : f.name),
                                subtitle: Text('${f.dev.remoteId} · ${f.rssi} dBm'),
                                trailing: FilledButton(
                                  onPressed: () async {
                                    await Scan.stop();
                                    await st.useSrc(BleTel(f.dev));
                                  },
                                  child: const Text('Bağlan'),
                                ),
                              ))
                          .toList(),
                    );
                  },
                ),
                const Divider(height: 32),
                Text('Simülasyon (robot olmadan)', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                DropdownButton<Scn>(
                  value: scn,
                  isExpanded: true,
                  items: Scn.values
                      .map((s) => DropdownMenuItem(value: s, child: Text(scnTr(s))))
                      .toList(),
                  onChanged: (v) => setState(() => scn = v!),
                ),
                Row(children: [
                  FilledButton.tonal(
                      onPressed: () => st.useSim(scn), child: const Text('Simülasyonu başlat')),
                ]),
                if (h.src is SimTel) ...[
                  SwitchListTile(
                    title: const Text('Elle şarj sinyali (CHG)'),
                    value: (h.src as SimTel).chg,
                    onChanged: (v) => setState(() => (h.src as SimTel).chg = v),
                  ),
                  ListTile(
                    title: const Text('Robotu salla (toparlanma dene)'),
                    trailing: OutlinedButton(
                        onPressed: () => (h.src as SimTel).kick(), child: const Text('Salla')),
                  ),
                ],
                const Divider(height: 32),
                Text('Bağlantı kopmaları (son 10 dk)', style: Theme.of(context).textTheme.titleMedium),
                ...h.gaps.reversed.take(20).map((g) => ListTile(
                      dense: true,
                      leading: const Icon(Icons.link_off, color: warnC),
                      title: Text('${f1(g.dur / 1000)} s ${g.why == 'kesilme' ? 'bağlantı kesildi' : 'veri gelmedi'}'),
                    )),
                if (h.gaps.isEmpty) const Text('Kopma yok.'),
              ]),
            ),
          ]),
        );
      },
    );
  }
}
