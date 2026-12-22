import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/ble/tel.dart';
import '../core/geo/trk.dart';
import '../core/judge/judge.dart';
import '../main.dart';
import 'kit.dart';

/// Sunum / jüri modu: tam ekran, yatay, çok büyük rakamlar.
/// Çıkmak için sol üstteki kapat düğmesine UZUN basın.
class Jury extends StatefulWidget {
  final Task task;
  final Dir want;
  const Jury({super.key, required this.task, this.want = Dir.fwd});
  @override
  State<Jury> createState() => _JuryState();
}

class _JuryState extends State<Jury> {
  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations(
        [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    // ekran kilidi alttaki test ekranında açık kalır; onu o kapatır
    super.dispose();
  }

  Widget _tile(String l, String v, {Color? c, String? u}) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: FittedBox(
              alignment: Alignment.centerLeft,
              fit: BoxFit.scaleDown,
              child: Big(l, v, unit: u, color: c, size: 54),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final r = st.run;
        final t = st.hub.last;
        final tr = st.trk;
        final res = st.lastRes;
        final ms = r?.el ?? 0;
        final clock = '${(ms ~/ 60000).toString().padLeft(2, '0')}:'
            '${((ms % 60000) / 1000).toStringAsFixed(1).padLeft(4, '0').replaceAll('.', ',')}';
        return Scaffold(
          body: SafeArea(
            child: Column(children: [
              if (st.hub.sim || st.camSim) const Sim(),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
                child: Row(children: [
                  GestureDetector(
                    onLongPress: () => Navigator.pop(context),
                    child: const Padding(
                        padding: EdgeInsets.all(8), child: Icon(Icons.close, size: 28)),
                  ),
                  const SizedBox(width: 8),
                  Text('${taskTr[widget.task]} · Modül ${taskMod[widget.task]}',
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                  const Spacer(),
                  Tag('${connTr(st.hub.conn)} · ${f1(st.hub.hz)} Hz', st.hub.conn == Conn.on),
                ]),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(children: [
                    Expanded(child: Row(children: [
                      _tile('SAYAÇ', clock),
                      _tile('HAREKET', mvTr(tr.mv),
                          c: tr.mv == Mv.fall ? badC : (tr.mv == Mv.recover ? warnC : null)),
                      _tile('YÖN', dirTr(tr.dir == Dir.none ? tr.lastDir : tr.dir)),
                    ])),
                    Expanded(child: Row(children: [
                      _tile('ŞARJ', t?.bat == null ? '—' : '${t!.bat}', u: '%'),
                      _tile('ŞARJ OLUYOR', t?.chg == null ? '—' : (t!.chg! ? 'EVET' : 'HAYIR'),
                          c: t?.chg == true ? okC : null),
                      _tile('EĞİM', t == null ? '—' : f1(t.tilt), u: '°'),
                      _tile('MESAFE', f1(r?.j.net ?? 0), u: 'cm'),
                    ])),
                  ]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Row(children: [
                  if (r == null && res != null && res['task'] == widget.task.name)
                    Verdict(res['verdict'] == 'gecti', size: 40),
                  const Spacer(),
                  if (r == null)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(minimumSize: const Size(260, 64)),
                      icon: const Icon(Icons.play_arrow, size: 32),
                      label: const Text('Testi Başlat', style: TextStyle(fontSize: 22)),
                      onPressed: st.canStart(widget.task)
                          ? () => st.start(widget.task, want: widget.want)
                          : null,
                    )
                  else
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                          minimumSize: const Size(260, 64), backgroundColor: badC),
                      icon: const Icon(Icons.stop, size: 32),
                      label: const Text('Testi Bitir', style: TextStyle(fontSize: 22)),
                      onPressed: () => st.stop(),
                    ),
                ]),
              ),
            ]),
          ),
        );
      },
    );
  }
}
