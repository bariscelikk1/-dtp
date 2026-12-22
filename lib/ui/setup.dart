import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/geo/hom.dart';
import '../core/judge/judge.dart' show f1;
import '../main.dart';
import 'kit.dart';

/// Canlı kamera önizlemesi (kurulum ve test ekranlarında).
class CamView extends StatelessWidget {
  const CamView({super.key});
  @override
  Widget build(BuildContext context) {
    final c = st.cam.ctl;
    if (st.camSim) {
      return Container(
        height: 200,
        alignment: Alignment.center,
        color: Colors.black12,
        child: const Text('Kamera simülasyonu açık'),
      );
    }
    if (c == null || !st.cam.ready) {
      return Container(
        height: 200,
        alignment: Alignment.center,
        color: Colors.black12,
        child: Text(st.camErr ?? 'Kamera hazırlanıyor…', textAlign: TextAlign.center),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        // dikey tutuşta önizleme ekranı kaplamasın
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.45),
        child: Center(
          child: AspectRatio(
            aspectRatio: MediaQuery.orientationOf(context) == Orientation.portrait
                ? 1 / c.value.aspectRatio
                : c.value.aspectRatio,
            child: CameraPreview(c),
          ),
        ),
      ),
    );
  }
}

class Setup extends StatefulWidget {
  const Setup({super.key});
  @override
  State<Setup> createState() => _SetupState();
}

class _SetupState extends State<Setup> {
  int step = 0;
  final wC = TextEditingController(text: '150');
  final dC = TextEditingController(text: '120');
  final realC = TextEditingController(text: '100');
  P? a, b;
  String? msg;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    Permission.camera.request().then((s) {
      if (s.isGranted) st.openCam();
    });
  }

  void _say(String? m) => setState(() => msg = m);

  double? _num(TextEditingController c) => double.tryParse(c.text.replaceAll(',', '.'));

  Future<void> _floor() async {
    final w = _num(wC), d = _num(dC);
    if (w == null || d == null || w < 30 || d < 30) {
      return _say('Genişlik ve derinliği cm olarak girin (en az 30).');
    }
    setState(() => busy = true);
    st.startFloor();
    await Future.delayed(const Duration(seconds: 3));
    final e = st.makeFloor(w, d);
    setState(() => busy = false);
    _say(e ?? 'Zemin kuruldu ✓');
    if (e == null) setState(() => step = 2);
  }

  void _mark(bool first) {
    final r = st.robotAvg();
    if (r == null) return _say('Robot işaretçisi (ID 0) görülmüyor.');
    setState(() => first ? a = r.$1 : b = r.$1);
    _say(first ? 'A noktası kaydedildi' : 'B noktası kaydedildi');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final ids = st.seenIds;
        final f = st.floor;
        final steps = <Step>[
          Step(
            title: const Text('Telefonu sabitle'),
            content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('• Telefonu tripod/tutucuyla, robotun tüm hareket alanını görecek şekilde sabitleyin.\n'
                  '• Mümkünse yerden 1,2 m veya daha yüksek ve aşağı doğru dik bakacak şekilde koyun '
                  '(yükseklik etkisini küçültür).\n'
                  '• Ana (1x) kamera kullanılır. Dört köşe işaretçisi ve robotun tüm yolu görüntüde olmalı.'),
              const SizedBox(height: 8),
              Wrap(spacing: 6, children: [
                for (final i in [1, 2, 3, 4]) Tag('ID $i', ids.contains(i) ? true : false),
                Tag('Robot (ID 0)', st.robotMark != null ? true : false),
                Tag('${st.fps} fps', st.fps >= 15 ? true : null),
              ]),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Kamera simülasyonu (işaretçisiz geliştirme)'),
                subtitle: const Text('Sahte robot hareketi üretir. Kayıtlar SİMÜLASYON olarak işaretlenir.'),
                value: st.camSim,
                onChanged: (v) => setState(() => st.camSim = v),
              ),
            ]),
          ),
          Step(
            title: const Text('Zemin işaretçileri'),
            content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('ID 1 sol arka, ID 2 sağ arka, ID 3 sol ön, ID 4 sağ ön. '
                  'Mesafeler işaretçi MERKEZLERİ arasıdır (cm).'),
              Row(children: [
                Expanded(child: TextField(controller: wC, keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Genişlik 1–2 (cm)'))),
                const SizedBox(width: 12),
                Expanded(child: TextField(controller: dC, keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Derinlik 1–3 (cm)'))),
              ]),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: busy ? null : _floor,
                child: Text(busy ? 'Ölçülüyor (3 s)…' : 'İşaretçileri ölç ve kur'),
              ),
              if (f != null) Text('Kurulu: ${f1(f.w)} × ${f1(f.d)} cm'),
            ]),
          ),
          Step(
            title: const Text('Robot ön yönü'),
            content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Robotu alanın ortasına, önü ID 3–4 tarafına (ileri) bakacak şekilde koyun. '
                  'Aşağıdan, ölçülen açı ≈ 90° olacak seçeneği seçin.'),
              const SizedBox(height: 8),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('0°')),
                  ButtonSegment(value: 90, label: Text('90°')),
                  ButtonSegment(value: 180, label: Text('180°')),
                  ButtonSegment(value: 270, label: Text('270°')),
                ],
                selected: {f?.front ?? 0},
                onSelectionChanged: f == null ? null : (s) => st.setFront(s.first),
              ),
              const SizedBox(height: 8),
              Text('Ölçülen yön: ${st.trk.yaw == null ? '—' : '${f1(st.trk.yaw!)}°'}',
                  style: const TextStyle(fontSize: 18, fontFeatures: tab)),
            ]),
          ),
          Step(
            title: const Text('Ölçek kalibrasyonu (zorunlu)'),
            content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Robot işaretçisi yerden yüksekte olduğu için kamera mesafeyi büyük ölçer. '
                  'Yere metreyle iki nokta işaretleyin (ör. 100 cm). Robotu önce A\'ya koyup kaydedin, '
                  'sonra B\'ye koyup kaydedin.'),
              Row(children: [
                FilledButton.tonal(onPressed: () => _mark(true), child: Text(a == null ? 'A kaydet' : 'A ✓')),
                const SizedBox(width: 8),
                FilledButton.tonal(onPressed: () => _mark(false), child: Text(b == null ? 'B kaydet' : 'B ✓')),
                const SizedBox(width: 12),
                Expanded(child: TextField(controller: realC, keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Gerçek A–B (cm)'))),
              ]),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: a == null || b == null
                    ? null
                    : () {
                        final e = st.setScale(a!, b!, _num(realC) ?? 100);
                        if (e == null) a = b = null; // eski noktalar yeni katsayıyla kullanılmasın
                        _say(e ?? 'Ölçek kaydedildi ✓');
                      },
                child: const Text('Ölçeği hesapla'),
              ),
              if (f != null) Text('Ölçek katsayısı: ${f.k.toStringAsFixed(3)}'),
            ]),
          ),
          Step(
            title: const Text('Şarj konumunu öğret'),
            content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Robotu istasyona doğru yerleştirin; şarj başladığında (CHG) "Öğret"e basın. '
                  'Şarj Etme ve Bütünleşik Görev bu konumu kullanır.'),
              const SizedBox(height: 8),
              FilledButton(onPressed: () => _say(st.teachDock() ?? 'Şarj konumu kaydedildi ✓'),
                  child: const Text('Öğret')),
              if (st.dock != null)
                Text('Kayıtlı: (${f1(st.dock!.p.x)}, ${f1(st.dock!.p.y)}) cm, '
                    '${f1(st.dock!.yaw)}°, eğim ${f1(st.dock!.tilt)}°'),
            ]),
          ),
          Step(
            title: const Text('Kilitle ve hazır'),
            content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Odak ve pozlama kilitlenir. Telefon bundan sonra kımıldatılmamalı; '
                  'kımıldarsa uygulama uyarır ve kurulumu yenilemeniz gerekir.'),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: () async {
                  await st.cam.lock();
                  if (context.mounted) Navigator.pop(context);
                },
                child: const Text('Kilitle ve bitir'),
              ),
            ]),
          ),
        ];
        return Scaffold(
          appBar: AppBar(title: const Text('Kurulum')),
          body: ListView(padding: const EdgeInsets.all(12), children: [
            const CamView(),
            if (st.phoneMoved)
              const Padding(padding: EdgeInsets.only(top: 8),
                  child: Tag('Telefon kımıldadı — zemini yeniden kurun', null)),
            if (msg != null)
              Padding(padding: const EdgeInsets.only(top: 8), child: Text(msg!,
                  style: const TextStyle(fontWeight: FontWeight.w600))),
            Stepper(
              physics: const NeverScrollableScrollPhysics(),
              currentStep: step,
              onStepTapped: (i) => setState(() => step = i),
              onStepContinue: () => setState(() => step = (step + 1).clamp(0, steps.length - 1)),
              onStepCancel: () => setState(() => step = (step - 1).clamp(0, steps.length - 1)),
              steps: steps,
              controlsBuilder: (_, d) => Row(children: [
                TextButton(onPressed: d.onStepContinue, child: const Text('İleri')),
                TextButton(onPressed: d.onStepCancel, child: const Text('Geri')),
              ]),
            ),
          ]),
        );
      },
    );
  }
}
