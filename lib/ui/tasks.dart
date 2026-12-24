import 'dart:math';

import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/ble/tel.dart';
import '../core/geo/trk.dart';
import '../core/judge/judge.dart';
import '../core/st.dart';
import '../main.dart';
import 'cam.dart';
import 'jury.dart';
import 'kit.dart';
import 'result.dart';

/// Görev seçimi + ön koşul kontrolü.
class Tasks extends StatefulWidget {
  const Tasks({super.key});
  @override
  State<Tasks> createState() => _TasksState();
}

class _TasksState extends State<Tasks> {
  Task? sel;
  Dir want = Dir.fwd;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text('Görev Seçimi')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          for (final t in Task.values)
            Card(
              color: sel == t ? Theme.of(context).colorScheme.primaryContainer : null,
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                contentPadding: const EdgeInsets.all(14),
                leading: CircleAvatar(child: Text(taskMod[t]!)),
                title: Text(taskTr[t]!, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
                subtitle: Text('Modül ${taskMod[t]} · ${taskRule[t]}'),
                onTap: () => setState(() => sel = t),
              ),
            ),
          if (sel != null) ...[
            const SizedBox(height: 8),
            if (sel == Task.yon) ...[
              const Text('Beklenen yön:'),
              const SizedBox(height: 6),
              SegmentedButton<Dir>(
                segments: const [
                  ButtonSegment(value: Dir.fwd, label: Text('İleri')),
                  ButtonSegment(value: Dir.back, label: Text('Geri')),
                ],
                selected: {want},
                onSelectionChanged: (s) => setState(() => want = s.first),
              ),
              const SizedBox(height: 12),
            ],
            if (sel == Task.but)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Ö5 oturumuna say (4 bağımsız deneme)'),
                subtitle: Text(st.hub.sim || st.camSim
                    ? 'Simülasyon denemeleri Ö5 oturumuna sayılmaz'
                    : st.o5 == null || st.o5!.full
                    ? 'Başlatınca yeni oturum açılır'
                    : 'Açık oturum: ${st.o5!.ids.length}/4 deneme'),
                value: st.useO5,
                onChanged: (v) => setState(() => st.useO5 = v),
              ),
            Text('Ön koşullar', style: Theme.of(context).textTheme.titleMedium),
            for (final c in st.checks(sel!))
              ListTile(
                dense: true,
                leading: Icon(c.$2 ? Icons.check_circle : Icons.cancel, color: c.$2 ? okC : badC),
                title: Text(c.$1),
              ),
            ListTile(
              dense: true,
              leading: Icon(st.boxSeen ? Icons.check_circle : Icons.info_outline,
                  color: st.boxSeen ? okC : warnC),
              title: Text(st.boxSeen
                  ? 'Kutu işaretçisi (ID 6) görünüyor: kutu otomatik izlenecek'
                  : 'Kutu işaretçisi (ID 6) görünmüyor: kutuyu jüri gözler'),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              icon: const Icon(Icons.play_arrow),
              label: const Text('Teste geç'),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => Live(task: sel!, want: want))),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Canlı test ekranı.
class Live extends StatefulWidget {
  final Task task;
  final Dir want;
  const Live({super.key, required this.task, required this.want});
  @override
  State<Live> createState() => _LiveState();
}

class _LiveState extends State<Live> {
  bool started = false;

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    st.addListener(_watch);
  }

  @override
  void dispose() {
    st.removeListener(_watch);
    WakelockPlus.disable();
    super.dispose();
  }

  void _watch() {
    if (started && !st.starting && st.run == null && st.lastRes != null && mounted &&
        (ModalRoute.of(context)?.isCurrent ?? false)) {
      started = false;
      Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => Result(res: st.lastRes!)));
    }
  }

  String _clock(int ms) {
    final s = ms / 1000;
    final m = s ~/ 60;
    final r = s - m * 60;
    return '${m.toString().padLeft(2, '0')}:${r.toStringAsFixed(1).padLeft(4, '0').replaceAll('.', ',')}';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final r = st.run;
        final tr = st.trk;
        final t = st.hub.last;
        final f = st.floor;
        final can = st.canStart(widget.task);
        final panel = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Big('Süre', r == null ? '00:00,0' : _clock(r.el), size: 44)),
            Tag(connTr(st.hub.conn), st.hub.conn == Conn.on),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            Tag(mvTr(tr.mv), tr.mv == Mv.fall ? false : (tr.mv == Mv.recover ? null : true)),
            Tag('Yön: ${dirTr(tr.dir == Dir.none ? tr.lastDir : tr.dir)}', tr.dir != Dir.none ? true : null),
            if (!st.camSim && st.robotMark == null) const Tag('Robot görülmüyor', false),
            if (st.bot?.docking == true) Tag(st.bot!.dockTxt.isEmpty ? 'Yanaşıyor' : st.bot!.dockTxt, true),
            if (st.bot?.hand == true)
              Tag(st.bot!.flag('handReady') ? 'Eldiven sürüyor' : 'Eldiven hazır değil',
                  st.bot!.flag('handReady') ? true : null),
            if (st.phoneMoved) const Tag('Telefon kımıldadı', null),
            if (!st.camSim && f?.approx == true) const Tag('Yaklaşık ölçüm', null),
            if (r?.j.boxOn ?? st.boxSeen)
              Tag(r?.j.boxFell == true
                      ? 'Kutu kaydı'
                      : st.boxSeen ? 'Kutu yerinde' : 'Kutu görünmüyor',
                  r?.j.boxFell == true ? false : (st.boxSeen ? true : null)),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 24, runSpacing: 12, children: [
            Big('Mesafe', f1(r?.j.net ?? 0), unit: 'cm'),
            Big('Açı (Δ)', tr.yaw == null || r?.j.yaw0 == null ? '—' : f1(_dyaw(tr.yaw!, r!.j.yaw0!)), unit: '°'),
            Big('Konum', tr.pos == null ? '—' : '${f1(tr.pos!.x)} ; ${f1(tr.pos!.y)}', unit: 'cm', size: 20),
            Big('Şarj', t?.bat == null ? '—' : '${t!.bat}', unit: '%', color: t?.chg == true ? okC : null),
            Big('Şarj oluyor', t?.chg == null ? '—' : (t!.chg! ? 'Evet' : 'Hayır'), size: 22),
            Big('Eğim', t == null ? '—' : f1(t.tilt), unit: '°'),
            Big('Veri', '${f1(st.hub.hz)} Hz', size: 22),
          ]),
          const SizedBox(height: 12),
          _progress(r),
          const SizedBox(height: 12),
          if (r == null)
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(60)),
              icon: const Icon(Icons.play_arrow, size: 30),
              label: Text(can ? 'Testi Başlat' : 'Ön koşullar sağlanmadı',
                  style: const TextStyle(fontSize: 20)),
              onPressed: can
                  ? () async {
                      started = true;
                      await st.start(widget.task, want: widget.want);
                    }
                  : null,
            )
          else
            FilledButton.icon(
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(60), backgroundColor: badC),
              icon: const Icon(Icons.stop, size: 30),
              label: const Text('Testi Bitir', style: TextStyle(fontSize: 20)),
              onPressed: () => st.stop(),
            ),
        ]);
        final map = MapView(
          w: st.camSim ? 200 : f?.w ?? 200,
          d: st.camSim ? 170 : f?.d ?? 150,
          trail: st.trail,
          pos: tr.pos,
          yaw: tr.yaw,
          dock: st.camSim ? null : st.dock,
          zoneR: st.cfg.zoneR,
          zoneAng: st.cfg.zoneAng,
        );
        return PopScope(
          canPop: !st.busy,
          onPopInvokedWithResult: (did, _) {
            if (did) return;
            ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Test sürüyor. Önce "Testi Bitir"e basın.')));
          },
          child: Scaffold(
          appBar: AppBar(
            title: Text('${taskTr[widget.task]} · Modül ${taskMod[widget.task]}'),
            actions: [
              IconButton(
                tooltip: 'Sunum / jüri modu',
                icon: const Icon(Icons.slideshow),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => Jury(task: widget.task, want: widget.want))),
              ),
            ],
          ),
          body: Column(children: [
            if (st.hub.sim || st.camSim) const Sim(),
            Expanded(
              child: LayoutBuilder(builder: (context, c) {
                if (c.maxWidth > 800) {
                  return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(flex: 5, child: ListView(padding: const EdgeInsets.all(12),
                        children: [const CamView(), const SizedBox(height: 12), map])),
                    Expanded(flex: 4, child: ListView(padding: const EdgeInsets.all(16), children: [panel])),
                  ]);
                }
                return ListView(padding: const EdgeInsets.all(12), children: [
                  const CamView(),
                  const SizedBox(height: 12),
                  panel,
                  const SizedBox(height: 12),
                  map,
                ]);
              }),
            ),
          ]),
          ),
        );
      },
    );
  }

  double _dyaw(double a, double b) {
    var d = (a - b) % 360;
    if (d > 180) d -= 360;
    return d;
  }

  Widget _progress(Run? r) {
    if (r == null) return const SizedBox.shrink();
    final j = r.j;
    final c = j.c;
    switch (widget.task) {
      case Task.stat:
        final v = min(1.0, r.el / (c.statS * 1000));
        return _bar('30 s denge', v, '${f1(r.el / 1000)} / ${f1(c.statS)} s');
      case Task.yon:
        final v = min(1.0, j.dist / c.dMax);
        return _bar('Hedef bant ${f1(c.dMin)}–${f1(c.dMax)} cm', v, '${f1(j.dist)} cm',
            band: (c.dMin / c.dMax, 1.0));
      case Task.sarj:
        return Text(j.arrAt == null
            ? 'Aşama: istasyona yerleşme bekleniyor'
            : j.chgAt == null
                ? 'Aşama: yerleşti, şarj bekleniyor (≤ ${f1(c.chgWin)} s)'
                : 'Aşama: şarj başladı, doğrulanıyor');
      case Task.but:
        const names = ['Hedefe gitme', 'Hedefte bekleme', 'Yaklaşma bölgesi', 'Yerleşme', 'Şarj'];
        return Wrap(spacing: 6, runSpacing: 6, children: [
          for (var i = 0; i < names.length; i++)
            Tag(names[i], i < j.stage ? true : (i == j.stage ? null : false)),
        ]);
    }
  }

  Widget _bar(String l, double v, String txt, {(double, double)? band}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$l · $txt'),
          const SizedBox(height: 6),
          Stack(children: [
            LinearProgressIndicator(value: v, minHeight: 14, borderRadius: BorderRadius.circular(7)),
            if (band != null)
              Positioned.fill(
                child: FractionallySizedBox(
                  alignment: Alignment.centerRight,
                  widthFactor: band.$2 - band.$1,
                  child: Container(color: okC.withValues(alpha: 0.25)),
                ),
              ),
          ]),
        ],
      );
}
