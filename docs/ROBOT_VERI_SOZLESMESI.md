# Robot → Telefon Veri Sözleşmesi

> Robot ekibi (ESP32 yazılımı) için. Uygulama robottan veriyi **bu formatta** bekler.
> Değiştirmek isterseniz haber verin; uygulamada tek dosya (`lib/core/ble/spec.dart`) değişir.
> Durum: **ÖNERİ — ekiple teyit edilecek.**

## Bağlantı

| Öğe | Değer |
|---|---|
| Bağlantı | Bluetooth Low Energy (BLE) |
| Cihaz adı | `CDTP83-ROBOT` |
| Servis UUID | `cd7a0001-0083-4e5b-9c1d-7a3f0b5e2d10` (yayın paketinde olmalı) |
| Telemetri karakteristiği | `cd7a0002-0083-4e5b-9c1d-7a3f0b5e2d10` — Read + **Notify** |

## Paket (saniyede 1 kez)

Tek satır JSON, en çok 120 bayt:

```json
{"bat":87,"v":12.1,"chg":true,"tilt":-1.8,"tmax":3.2,"mode":"balance","seq":123}
```

| Alan | Zorunlu | Anlam |
|---|---|---|
| `bat` | ✓ | Pil yüzdesi (0–100). 3S: 9,6 V ≈ %0, 12,6 V ≈ %100 |
| `v` |  | Pil gerilimi (V) |
| `chg` | ✓ | Şarj oluyor mu. **Şarj modülünün CHG donanım sinyalinden okunmalı** (şartname: gösterge yazılımla yakılamaz) |
| `tilt` | ✓ | Anlık gövde eğimi (°). + öne eğik, 0 dik |
| `tmax` |  | **Son 1 saniyedeki en büyük mutlak eğim** (°). 1 Hz'te kaçabilecek sallanma/düşmeyi yakalamak için. Denge döngüsünde `max(tmax, abs(tilt))` tutup her gönderimden sonra sıfırlayın |
| `mode` |  | `idle` (motorlar kapalı), `balance`, `recover` (toparlanıyor), `fault` (düştü / hata) |
| `seq` | ✓ | Her pakette 1 artan sayaç |

## Kurallar

1. **1 Hz** gönderin (şartname §5.2).
2. Bağlantı kopunca **hemen yeniden yayına** başlayın (`onDisconnect` → `startAdvertising()`); şartname 2 sn'den uzun kopmaya izin vermiyor.
3. JSON tek pakete sığsın diye `BLEDevice::setMTU(185)`.
4. Eksik/bozuk paket uygulamayı çökertmez ama sayılır; zorunlu alanları eksik göndermeyin.

## Test

- Örnek kod: `esp32_ornek/telemetri_ornek/telemetri_ornek.ino` (sahte değer yollar).
- Telefonda **nRF Connect** uygulamasıyla `CDTP83-ROBOT`'a bağlanıp telemetri karakteristiğinde Notify'ı açın; saniyede bir JSON görmelisiniz.
- Sonra ÇDTP Değerlendirici → Robot Bağlantısı → Robotu tara → Bağlan. "Ölçülen hız" ≈ 1,0 Hz olmalı.
