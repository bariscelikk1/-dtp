import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'spec.dart';
import 'tel.dart';

/// Tarama sonucu (UI için sade).
class Found {
  final BluetoothDevice dev;
  final String name;
  final int rssi;
  Found(this.dev, this.name, this.rssi);
}

/// Servis UUID'si ile robot tarar.
class Scan {
  static Stream<List<Found>> results() =>
      FlutterBluePlus.scanResults.map((l) => l
          .map((r) => Found(
                r.device,
                r.advertisementData.advName.isNotEmpty
                    ? r.advertisementData.advName
                    : r.device.platformName,
                r.rssi,
              ))
          .toList());

  static Future<void> start() async {
    await FlutterBluePlus.stopScan();
    await FlutterBluePlus.startScan(
      withServices: [Guid(Spec.svc)],
      timeout: const Duration(seconds: 8),
    );
  }

  static Future<void> stop() => FlutterBluePlus.stopScan();
}

/// Gerçek robot bağlantısı. Kopunca beklemeden yeniden bağlanır
/// (ŞART §5.2: bağlantı 2 sn'den fazla kopmamalı).
class BleTel implements TelSrc {
  final BluetoothDevice dev;
  final _raw = StreamController<String>.broadcast();
  final _conn = StreamController<Conn>.broadcast();
  StreamSubscription? _st, _val;
  bool _quit = false, _busy = false, _up = false;

  BleTel(this.dev) {
    _st = dev.connectionState.listen((s) {
      if (s == BluetoothConnectionState.disconnected && _up && !_quit) {
        _up = false;
        _conn.add(Conn.retry);
        _retry();
      }
    });
    _open().then((ok) {
      if (!ok && !_quit) _retry();
    });
  }

  @override
  bool get sim => false;
  @override
  Stream<String> get raw => _raw.stream;
  @override
  Stream<Conn> get conn => _conn.stream;

  Future<bool> _open() async {
    if (_busy) return false;
    _busy = true;
    try {
      _conn.add(Conn.connecting);
      await dev.connect(timeout: const Duration(seconds: 4), autoConnect: false);
      if (Platform.isAndroid) {
        try {
          await dev.requestMtu(Spec.mtu);
        } catch (_) {}
      }
      final svcs = await dev.discoverServices();
      BluetoothCharacteristic? ch;
      for (final s in svcs) {
        if (s.uuid == Guid(Spec.svc)) {
          for (final c in s.characteristics) {
            if (c.uuid == Guid(Spec.tel)) ch = c;
          }
        }
      }
      if (ch == null) throw StateError('Telemetri karakteristiği yok');
      await _val?.cancel();
      _val = ch.onValueReceived.listen((v) {
        _raw.add(utf8.decode(v, allowMalformed: true));
      });
      await ch.setNotifyValue(true);
      _up = true;
      _conn.add(Conn.on);
      return true;
    } catch (_) {
      return false;
    } finally {
      _busy = false;
    }
  }

  /// 0,5 s'den başlayıp 2 s'ye kadar artan aralıkla dener.
  Future<void> _retry() async {
    var wait = 500;
    while (!_quit) {
      if (await _open()) return;
      _conn.add(Conn.retry);
      await Future.delayed(Duration(milliseconds: wait));
      wait = (wait * 1.5).clamp(500, 2000).toInt();
    }
  }

  @override
  Future<void> stop() async {
    _quit = true;
    await _val?.cancel();
    await _st?.cancel();
    try {
      await dev.disconnect();
    } catch (_) {}
    _conn.add(Conn.off);
  }
}
