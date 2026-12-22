import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:opencv_dart/opencv_dart.dart' as cv;

import '../geo/hom.dart';

/// Algılanan işaretçi: kimlik + 4 köşe (piksel; TL, TR, BR, BL).
class Marker {
  final int id;
  final List<P> c;
  Marker(this.id, this.c);
  P get mid => center(c);
}

/// Gri görüntü karesi (Y düzlemi veya BGRA).
class Frame {
  final int w, h, stride;
  final bool bgra;
  final Uint8List bytes;
  final int t; // monotonik ms
  Frame(this.w, this.h, this.stride, this.bgra, this.bytes, this.t);
}

/// ArUco (DICT_4X4_50) algılayıcı. Ayrı bir isolate'ta çalışır; işlemci
/// meşgulken gelen kareler atılır (en yeni kare politikası).
///
/// OpenCV yalnızca burada kullanılır: kare → [Marker] listesi.
/// Geri kalan tüm hesap saf Dart'tadır (geo/, judge/).
class Det {
  SendPort? _to;
  final _from = ReceivePort();
  Isolate? _iso;
  bool busy = false;
  final _out = StreamController<(int, List<Marker>)>.broadcast();
  final _ready = Completer<void>();

  /// (kare zamanı, işaretçiler)
  Stream<(int, List<Marker>)> get out => _out.stream;

  Future<void> start() async {
    _iso = await Isolate.spawn(_work, _from.sendPort);
    _from.listen((m) {
      if (m is SendPort) {
        _to = m;
        if (!_ready.isCompleted) _ready.complete();
        return;
      }
      busy = false;
      final (t, raw) = m as (int, List<List<num>>);
      final list = raw
          .map((r) => Marker(r[0].toInt(), [
                P(r[1].toDouble(), r[2].toDouble()),
                P(r[3].toDouble(), r[4].toDouble()),
                P(r[5].toDouble(), r[6].toDouble()),
                P(r[7].toDouble(), r[8].toDouble()),
              ]))
          .toList();
      _out.add((t, list));
    });
    await _ready.future;
  }

  /// Meşgulse kareyi atar ve false döner.
  bool push(Frame f) {
    if (busy || _to == null) return false;
    busy = true;
    _to!.send((
      f.w,
      f.h,
      f.stride,
      f.bgra,
      TransferableTypedData.fromList([f.bytes]),
      f.t,
    ));
    return true;
  }

  void stop() {
    _iso?.kill(priority: Isolate.immediate);
    _from.close();
  }

  static void _work(SendPort back) {
    final inbox = ReceivePort();
    back.send(inbox.sendPort);
    final dict = cv.ArucoDictionary.predefined(cv.PredefinedDictionaryType.DICT_4X4_50);
    final prm = cv.ArucoDetectorParameters.empty();
    prm.cornerRefinementMethod = 1; // CORNER_REFINE_SUBPIX: köşeler daha hassas
    final det = cv.ArucoDetector.create(dict, prm);
    inbox.listen((m) {
      final (w, h, stride, bgra, ttd, t) =
          m as (int, int, int, bool, TransferableTypedData, int);
      final buf = ttd.materialize().asUint8List();
      final out = <List<num>>[];
      cv.Mat? img, gray;
      try {
        if (bgra) {
          img = cv.Mat.fromList(h, stride ~/ 4, cv.MatType.CV_8UC4, buf);
          gray = cv.cvtColor(img, cv.COLOR_BGRA2GRAY);
        } else {
          // Y düzlemi; satır adımı genişlikten büyük olabilir
          final g = stride == w ? buf : _pack(buf, w, h, stride);
          gray = cv.Mat.fromList(h, w, cv.MatType.CV_8UC1, g);
        }
        final (corners, ids, _) = det.detectMarkers(gray);
        final idl = ids.toList();
        for (var i = 0; i < idl.length; i++) {
          final c = corners[i].toList();
          if (c.length != 4) continue;
          out.add([
            idl[i],
            c[0].x, c[0].y, c[1].x, c[1].y,
            c[2].x, c[2].y, c[3].x, c[3].y,
          ]);
        }
      } catch (_) {
        // tek bir karede hata: boş liste dön, akış durmasın
      } finally {
        img?.dispose();
        gray?.dispose();
      }
      back.send((t, out));
    });
  }

  static Uint8List _pack(Uint8List b, int w, int h, int stride) {
    final o = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      o.setRange(y * w, y * w + w, b, y * stride);
    }
    return o;
  }
}
