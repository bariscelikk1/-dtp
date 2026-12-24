import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/ble/ctl.dart';
import '../core/ble/tel.dart';
import '../core/judge/judge.dart' show f1;
import '../main.dart';
import 'kit.dart';

/// Robotun web sayfasının yerine geçen kumanda.
class Drive extends StatefulWidget {
  const Drive({super.key});
  @override
  State<Drive> createState() => _DriveState();
}

const _modes = {
  'hold': ('Yerinde dur', 'Olduğu yeri ve yönü korur. Yön tuşları kapalıdır.'),
  'balance': ('Denge', 'Yalnız dengede durur, itilirse yerini korumaz.'),
  'glove': ('Adım adım', 'Her basış bir hareket: ileri/geri 50 cm, sağ/sol 90°.'),
  'drive': ('Sürüş', 'Tuşu basılı tut, gider. Bırakınca durur.'),
  'hand': ('Eldiven', 'Robotu eldiven sürer. Puanlanan testlerde bunu kullanın.'),
};

class _DriveState extends State<Drive> with WidgetsBindingObserver {
  final held = <int, String>{}; // parmak -> yön
  double v = 0.20, w = 0.40;
  bool on = true; // uygulama önde
  Ctl? _was;
  final _cmd = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WakelockPlus.enable();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    on = s == AppLifecycleState.resumed;
    final b = st.bot;
    if (b == null) return;
    b.view = on;
    if (!on) {
      held.clear();
      b.leave();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    WakelockPlus.disable();
    final b = st.bot;
    if (b != null) {
      b.view = false;
      b.leave();
    }
    _cmd.dispose();
    super.dispose();
  }

  void _down(Ctl b, int p, String d) {
    if (!b.ready) return;
    if (b.mode == 'glove') {
      if (held.isEmpty) b.send(const {'up': 'forward', 'down': 'backward'}[d] ?? d);
      setState(() => held[p] = d);
    } else if (b.mode == 'drive') {
      setState(() => held[p] = d);
      _go(b);
    }
  }

  void _up(Ctl b, int p) {
    if (held.remove(p) == null) return;
    setState(() {});
    if (b.mode == 'drive') _go(b);
  }

  void _go(Ctl b) {
    double k(String x) => held.containsValue(x) ? 1 : 0;
    b.drive((k('up') - k('down')) * v, (k('left') - k('right')) * w);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: st,
        builder: (context, _) {
          final b = st.bot;
          if (b != _was) held.clear();
          _was = b;
          b?.view = on;
          return Scaffold(
            appBar: AppBar(title: const Text('Kumanda')),
            body: SafeArea(
              child: b == null
                  ? ListView(padding: const EdgeInsets.all(16), children: const [_Need()])
                  : ListenableBuilder(listenable: b, builder: (context, _) => _body(context, b)),
            ),
          );
        },
      );

  Widget _body(BuildContext context, Ctl b) {
    final info = ListView(padding: const EdgeInsets.all(12), children: _info(context, b));
    return LayoutBuilder(
      builder: (_, c) => c.maxWidth > 700
          ? Row(children: [Expanded(child: info), SizedBox(width: 340, child: Center(child: _pad(b)))])
          : Column(children: [Expanded(child: info), const Divider(height: 1), _pad(b)]),
    );
  }

  // ---------------- Durum ve ayarlar ----------------

  List<Widget> _info(BuildContext context, Ctl b) {
    if (b.s == null || !b.fresh) {
      return [
        Wrap(children: [Tag(st.hub.conn == Conn.on ? 'Veri gecikiyor' : 'Robota bağlanılıyor…', null)]),
        const SizedBox(height: 12),
        const _Need(),
      ];
    }
    final m = _modes[b.mode];
    return [
      Wrap(spacing: 6, runSpacing: 6, children: [
        const Tag('Bağlı', true),
        Tag(b.armed ? 'Motorlar açık' : 'Motorlar kapalı', b.armed ? true : null),
        if (b.fault != null) Tag('Arıza: ${b.fault}', false),
        if (b.s!['balancePriority'] == true) const Tag('Önce denge, sürüş bekliyor', null),
      ]),
      if (b.msg.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(b.msg, style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
      const SizedBox(height: 12),
      Wrap(spacing: 28, runSpacing: 8, children: [
        Big('Eğim', f1(b.val('pitch')), unit: '°', size: 26),
        Big('Hız', f1(b.val('speed') * 100), unit: 'cm/s', size: 26),
        Big('Gidilen', f1(b.val('distance') * 100), unit: 'cm', size: 26),
      ]),
      const SizedBox(height: 12),
      _next(context, b),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final e in _modes.entries)
          ChoiceChip(
            label: Text(e.value.$1),
            selected: b.mode == e.key,
            onSelected: (_) {
              if (b.mode != e.key) b.send('mode ${e.key}');
            },
          ),
      ]),
      const SizedBox(height: 4),
      Text(m?.$2 ?? 'Mod: ${b.mode}'),
      if (b.mode == 'drive') ...[
        const SizedBox(height: 8),
        _slide('Hız', v * 100, b.val('maxSpeed', 0.4) * 100, 'cm/s', (x) {
          v = x / 100;
          if (held.isNotEmpty) _go(b);
        }),
        _slide('Dönüş', w * 57.3, b.val('maxYawRate', 0.6) * 57.3, '°/s', (x) {
          w = x / 57.3;
          if (held.isNotEmpty) _go(b);
        }),
      ],
      if (b.hand) _glove(b),
      if (b.armed) ...[
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: b.docking ? () => b.send('dock off') : b.ready ? () => b.send('dock on') : null,
          icon: const Icon(Icons.ev_station),
          label: Text(b.docking ? 'Yanaşmayı bırak' : 'İstasyona yanaş'),
        ),
      ],
      if (b.dockTxt.isNotEmpty) Text(b.dockTxt),
      const SizedBox(height: 8),
      _more(context, b),
    ];
  }

  Widget _slide(String t, double x, double max, String u, void Function(double) f) => Row(children: [
        SizedBox(width: 56, child: Text(t)),
        Expanded(
          child: Slider(
            value: x.clamp(5, max),
            min: 5,
            max: max < 6 ? 6 : max,
            onChanged: (y) => setState(() => f(y)),
          ),
        ),
        SizedBox(width: 64, child: Text('${x.clamp(5, max).round()} $u')),
      ]);

  /// Sıradaki adım: güncelleme modu -> arıza -> kalibrasyon -> motorlar.
  Widget _next(BuildContext context, Ctl b) {
    if (b.armed) return const SizedBox.shrink();
    if (b.calOn) {
      final n = b.val('calibrationSamples', 800), k = b.val('samples');
      return _step('Kalibrasyon yapılıyor, robota dokunmayın',
          bar: (k / (n < 1 ? 1 : n)).clamp(0, 1).toDouble(),
          btn: 'İptal', go: () => b.send('cal cancel'));
    }
    if (b.ota) {
      return _step('Robot kod yükleme modunda, motorlar kilitli.',
          btn: 'Kilidi kaldır', go: () => b.send('ota off'));
    }
    if (b.fault != null) {
      return _step('Robot arıza verdi. Sebebini giderip hatayı silin.',
          btn: 'Hatayı sil', go: () => b.send('clear'));
    }
    if (!b.calOk) {
      return _step('Robotu dik ve sabit tutun, tekerlekler boşta olsun. Yaklaşık 4 saniye sürer.',
          btn: 'Kalibre et', go: () => b.send('cal level'));
    }
    return _step('Robotu dik tutun, sonra motorları açın.',
        btn: 'Motorları aç', go: () => b.send('arm'));
  }

  Widget _step(String t, {required String btn, required VoidCallback go, double? bar}) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(t),
            if (bar != null) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(value: bar, minHeight: 10),
            ],
            const SizedBox(height: 10),
            FilledButton(onPressed: go, child: Text(btn, style: const TextStyle(fontSize: 17))),
          ]),
        ),
      );

  Widget _more(BuildContext context, Ctl b) {
    final g = b.s!['gains'];
    final free = !b.armed && !b.calOn;
    return Column(children: [
      ExpansionTile(
        title: const Text('Kalibrasyon ve arıza'),
        childrenPadding: const EdgeInsets.all(12),
        children: [
          if (b.armed) const Text('Bunlar için önce motorları kapatın.'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _small('Kalibre et', free && !b.ota ? () => b.send('cal level') : null),
            _small('Yalnız gyro', free && !b.ota ? () => b.send('cal gyro') : null),
            _small('Hatayı sil', free ? () => b.send('clear') : null),
            _small('IR testi (konsola yazar)', () => b.send('ir on')),
            _small('IR testini kapat', () => b.send('ir off')),
            _small(b.ota ? 'Kod yüklemeyi kapat' : 'Kod yüklemeyi aç',
                free ? () => b.send(b.ota ? 'ota off' : 'ota on') : null),
          ]),
        ],
      ),
      if (g is Map)
        ExpansionTile(
          title: const Text('Denge ayarları (PID)'),
          subtitle: const Text('Değişiklik kaydedilmezse robot kapanınca kaybolur'),
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                _small('Robota kalıcı kaydet', b.ota ? null : () => b.send('gains save')),
                _small('Varsayılana dön', b.ota ? null : () => b.send('gains default')),
              ]),
            ),
            if (const ['', 'Kayıt bekliyor: motorlar kapanınca yazılacak.', 'Ayarlar robotta kayıtlı.',
                  'Kayıt yazılamadı.'].elementAtOrNull(b.val('gainSave').round()) case final String t
                when t.isNotEmpty)
              Text(t),
            for (final e in g.entries)
              ListTile(
                dense: true,
                title: Text('${e.key}'),
                trailing: Text('${e.value}', style: const TextStyle(fontSize: 15)),
                onTap: () => _gain(context, b, '${e.key}', '${e.value}'),
              ),
          ],
        ),
      ExpansionTile(
        title: const Text('Konsol'),
        childrenPadding: const EdgeInsets.all(12),
        children: [
          Row(children: [
            Expanded(
              child: TextField(
                controller: _cmd,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'Komut (ör. help, status)'),
                onSubmitted: (_) => _line(b),
              ),
            ),
            IconButton(onPressed: () => _line(b), icon: const Icon(Icons.send)),
          ]),
          const SizedBox(height: 8),
          SizedBox(
            height: 180,
            width: double.infinity,
            child: SingleChildScrollView(
              reverse: true,
              child: Text(b.log, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
            ),
          ),
        ],
      ),
    ]);
  }

  /// Eldiven: üç yön bir kez öğretilir, sonra etkinleştirilir.
  Widget _glove(Ctl b) {
    final on = b.flag('handOnline'), en = b.flag('handEnabled'), rdy = b.flag('handReady');
    final n = b.val('handStage').round(), free = on && !b.ota && !b.calOn;
    final lv = b.val('handSpeedLimit', 0.2) * 100, ly = b.val('handYawLimit', 0.3) * 57.3;
    void lim(double x, double y) =>
        b.send('hand limits ${(x / 100).toStringAsFixed(2)} ${(y / 57.3).toStringAsFixed(2)}');
    final f = b.val('handF'), r = b.val('handR'), big = f.abs() > r.abs() ? f.abs() : r.abs();
    final dir = big <= 10
        ? 'Dur'
        : [
            if (f.abs() > 0.3 * big) f > 0 ? 'İleri' : 'Geri',
            if (r.abs() > 0.3 * big) r > 0 ? 'Sağ' : 'Sol',
          ].join(' + ');
    return Card(
      margin: const EdgeInsets.only(top: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 6, runSpacing: 6, children: [
            Tag(on ? 'Eldiven bağlı' : 'Eldivenden veri yok', on),
            if (on) Tag(rdy ? 'Eldiven sürüyor' : en ? 'Eli düz tutun' : 'Eldiven kapalı', rdy ? true : null),
            if (on && n == 3) Tag('El: $dir', true),
          ]),
          const SizedBox(height: 10),
          if (n < 3)
            Text([
              'Eli düz ve yatay tutup 1\'e basın.',
              'Parmak uçlarını aşağı eğip 2\'ye basın.',
              'Elin sağ kenarını aşağı eğip 3\'e basın.',
            ][n < 0 ? 0 : n])
          else
            FilledButton(
              onPressed: en
                  ? () => b.send('hand off')
                  : free
                      ? () => b.send('hand on')
                      : null,
              child: Text(en ? 'Eldiveni kapat' : 'Eldiveni aç', style: const TextStyle(fontSize: 17)),
            ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _small('1 Düz el', free && !b.armed ? () => b.send('hand flat') : null),
            _small('2 Ön', free && !b.armed && n == 1 ? () => b.send('hand front') : null),
            _small('3 Sağ', free && !b.armed && n == 2 ? () => b.send('hand right') : null),
            _small('Merkezle', free && !en && n == 3 ? () => b.send('hand center') : null),
          ]),
          if (b.armed) const Text('Yön öğretmek için önce motorları kapatın.'),
          const SizedBox(height: 8),
          _lim('Hız', lv, 5, b.val('maxSpeed', 0.4) * 50, 'cm/s', (x) => lim(x, ly)),
          _lim('Dönüş', ly, 57.3 * 0.05, b.val('maxYawRate', 0.6) * 57.3 / 2, '°/s', (y) => lim(lv, y)),
          const Text('Bu ekrandan test ekranına geçebilirsiniz, eldiven çalışmaya devam eder. '
              'Uygulamayı kapatmayın: bağlantı kesilirse robot eldivenden çıkar.'),
        ]),
      ),
    );
  }

  /// Azalt / artır düğmeli ayar; robotun bildirdiği değeri gösterir.
  Widget _lim(String t, double x, double d, double max, String u, void Function(double) f) => Row(children: [
        Expanded(child: Text('$t: ${x.round()} $u')),
        IconButton(
            tooltip: '$t azalt',
            onPressed: x > d + 0.1 ? () => f((x - d).clamp(0, max).toDouble()) : null,
            icon: const Icon(Icons.remove_circle_outline)),
        IconButton(
            tooltip: '$t artır',
            onPressed: x < max - 0.1 ? () => f((x + d).clamp(0, max).toDouble()) : null,
            icon: const Icon(Icons.add_circle_outline)),
      ]);

  Widget _small(String t, VoidCallback? f) => OutlinedButton(onPressed: f, child: Text(t));

  void _line(Ctl b) {
    final c = _cmd.text.trim();
    if (c.isNotEmpty && b.send(c)) _cmd.clear();
  }

  Future<void> _gain(BuildContext context, Ctl b, String k, String old) async {
    var x = old;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(k),
        content: TextFormField(
          initialValue: old,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (y) => x = y,
          decoration: const InputDecoration(helperText: 'Robot dengedeyken hemen etkiler, az az değiştirin'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Uygula')),
        ],
      ),
    );
    final n = double.tryParse(x.trim().replaceAll(',', '.'));
    if (ok == true && n != null && n.isFinite && n >= 0) b.send('gain $k $n');
  }

  // ---------------- Yön tuşları ----------------

  Widget _pad(Ctl b) {
    final live = b.mode == 'drive' || b.mode == 'glove';
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (live) ...[
          _key(b, 'up', Icons.arrow_upward, 'İleri'),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _key(b, 'left', Icons.arrow_back, 'Sol'),
            const SizedBox(width: 6),
            _halt(b, 88, 62),
            const SizedBox(width: 6),
            _key(b, 'right', Icons.arrow_forward, 'Sağ'),
          ]),
          const SizedBox(height: 6),
          _key(b, 'down', Icons.arrow_downward, 'Geri'),
        ] else
          _halt(b, 200, 56),
        const SizedBox(height: 8),
        TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: badC),
          onPressed: () {
            held.clear();
            b.send('disarm');
          },
          icon: const Icon(Icons.power_settings_new),
          label: const Text('Motorları kapat (robot düşer, tutun)'),
        ),
      ]),
    );
  }

  Widget _halt(Ctl b, double x, double y) => SizedBox(
        width: x,
        height: y,
        child: FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: badC, foregroundColor: Colors.white, padding: EdgeInsets.zero),
          onPressed: () {
            held.clear();
            b.stop();
          },
          child: const Text('DUR', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        ),
      );

  Widget _key(Ctl b, String d, IconData i, String t) {
    final cs = Theme.of(context).colorScheme;
    final hot = held.containsValue(d), en = b.ready;
    return Semantics(
      button: true,
      label: t,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) => _down(b, e.pointer, d),
        onPointerUp: (e) => _up(b, e.pointer),
        onPointerCancel: (e) => _up(b, e.pointer),
        child: Container(
          key: ValueKey('yon-$d'),
          width: 88,
          height: 62,
          decoration: BoxDecoration(
            color: hot ? cs.primary : cs.primaryContainer.withValues(alpha: en ? 1 : 0.4),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(i, size: 32,
              color: hot ? cs.onPrimary : cs.onPrimaryContainer.withValues(alpha: en ? 1 : 0.4)),
        ),
      ),
    );
  }
}

/// Bağlantı yokken gösterilen yardım.
class _Need extends StatelessWidget {
  const _Need();
  @override
  Widget build(BuildContext context) => const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Telefonun Wi-Fi ayarından robotun kendi ağına bağlanın:\n'
              'Ağ: Denge-Sadik\nŞifre: SadikDenge2026\n'
              '"İnternet yok" derse bağlı kalmayı seçin. Aynı hotspot\'ta olmak da yeter.'),
          SizedBox(height: 12),
          WifiBox(),
          SizedBox(height: 16),
          Text('Bulunamazsa:\n'
              '• Mobil veriyi kapatın, telefon robotun ağında kalsın.\n'
              '• Hotspot kullanıyorsanız 2,4 GHz olsun.\n'
              '• Robotu kapatıp açın, 10 saniye bekleyin.'),
        ],
      );
}

/// Robotu ağda bulur veya elle yazılan adrese bağlanır.
class WifiBox extends StatefulWidget {
  const WifiBox({super.key});
  @override
  State<WifiBox> createState() => _WifiBoxState();
}

class _WifiBoxState extends State<WifiBox> {
  final c = TextEditingController(text: st.host);
  bool busy = false;
  String? err;

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    setState(() {
      busy = true;
      err = null;
    });
    String? h;
    try {
      h = await findBot(first: {st.host, ...botHosts}.toList());
    } catch (_) {}
    if (h != null) await st.wifi(h);
    if (!mounted) return;
    setState(() {
      busy = false;
      if (h == null) {
        err = 'Robot bu ağda bulunamadı.';
      } else {
        c.text = h;
      }
    });
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.icon(
            onPressed: busy ? null : _find,
            icon: busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.wifi_find),
            label: Text(busy ? 'Aranıyor…' : 'Robotu bul ve bağlan', style: const TextStyle(fontSize: 17)),
          ),
          if (err != null)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(err!, style: const TextStyle(color: badC))),
          Row(children: [
            Expanded(
              child: TextField(
                controller: c,
                autocorrect: false,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'Ya da adresi yazın'),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
                onPressed: busy ? null : () => st.wifi(c.text.trim()), child: const Text('Bağlan')),
          ]),
        ],
      );
}
