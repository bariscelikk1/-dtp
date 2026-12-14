# PROGRESS

> Yeni bir geliştirme oturumunda önce bu dosyayı okuyun. Geliştirme promptu: `docs/GELISTIRME_PROMPTU.md`.

## Durum (14.12.2026)

**İlk derleme turu tamamlandı: `flutter analyze` ve `flutter test` yeşil.** Flutter 3.50.1 / Dart 3.14.0 ile
`flutter create . --org edu.ytu.cdtp --project-name cdtp_eval --platforms android,ios` çalıştırıldı (android/ ios/
iskeleti eklendi, lib/pubspec korundu), `dart run tool/setup.dart` + `flutter pub get` sonrası aşağıdaki düzeltmeler yapıldı:

- `lib/ui/tasks.dart`: `_progress(dynamic r)` → `_progress(Run? r)`. Tip `dynamic` olduğu için `min(1.0, r.el / (c.statS*1000))`
  çağrısında `min`'in jenerik tip çıkarımı başarısız oluyordu (derleme hatası). `Run` tipini netleştirince hem hata
  giderildi hem de gereksiz `as Judge` cast'i kalktı.
- `lib/core/st.dart`: `Run` sınıfı dışarıdan `st.notifyListeners()` çağırıyordu; `notifyListeners` `ChangeNotifier`'da
  korumalı (protected) üye olduğu için bu, `St`'nin kendi kapsamı dışından çağrıldığında analizci uyarısı veriyordu.
  `St`'ye `void poke() => notifyListeners();` eklendi, `Run` artık `st.poke()` çağırıyor.
- `lib/ui/kit.dart`: gereksiz `dart:ui show FontFeature` import'u kaldırıldı (zaten `material.dart` ile geliyor).
- `lib/core/geo/hom.dart`, `lib/core/st.dart`, `lib/core/rec/pdf.dart`: sabit (const) olabilecek `P(0,0)` ve
  `pw.TextStyle(...)` çağrılarına `const` eklendi (lint: `prefer_const_constructors`).
- `analysis_options.yaml`: bu Flutter sürümü (3.50) `package:flutter/material.dart`'ı yeni/deneysel
  `package:material_ui` lehine "info" düzeyinde kullanımdan kaldırılmış işaretliyor (SDK çapında, 11 dosyada).
  `material_ui` henüz olgunlaşmamış ayrı bir SDK paketi; tüm UI katmanını ona taşımak bu aşamada riskli ve kapsam
  dışı — bilinçli karar: `material.dart`'ta kalınacak, `deprecated_member_use` analizci kuralı `ignore`'a alındı.
  **Not:** bu, projenin kendi kodunda ileride gerçek bir deprecated API kullanımını da gizleyebilir; gelecekte
  material_ui olgunlaşınca veya SDK material.dart'ı kaldırınca gözden geçirilmeli.
- `pubspec.lock`, `.metadata`, `android/`, `ios/` repoya eklendi (üretilen `build/`, `.gradle/`, `Pods/` zaten
  `.gitignore`'da). `flutter create`'in varsayılan `test/widget_test.dart`'ı (bizim `MyApp`/sayaç yapımızla
  uyumsuz şablon testi) silindi; `test/core_test.dart` dokunulmadı.
- Sürümler `pub get` ile çözüldü: `flutter_blue_plus 1.36.8`, `camera 0.11.4`, `opencv_dart 1.4.5` — hepsi
  pubspec'teki `^` kısıtlarıyla uyumlu, 1.x/0.x hat korunuyor (karar: CLAUDE.md).

**`flutter analyze`: 0 sorun. `flutter test`: 14/14 geçti** (`test/core_test.dart`, hiçbiri gevşetilmedi/silinmedi).

**Cihazda çalıştırma denemesi (dürüst sonuç):** bu ortamda yalnızca `macOS (desktop)` ve `Chrome (web)` cihazları var;
gerçek Android/iOS cihaz veya emülatör yok (Android SDK kurulu değil, Xcode eksik — yalnız CommandLineTools, CocoaPods yok).
- `flutter run -d macos`: proje yalnızca `android,ios` platformlarıyla oluşturulduğu için macOS masaüstü iskeleti yok →
  anında "No macOS desktop project configured" hatası. (Bilinçli: CLAUDE.md kararı Android+iOS'tur, masaüstü hedeflenmiyor.)
- `flutter run -d chrome`: derleme `dartcv4`/`ffi` paketlerinde "Only JS interop members may be 'external'" hatalarıyla
  çöküyor — `opencv_dart`/`dartcv4` native FFI'a dayanıyor, web desteklemiyor (beklenen sonuç).
- Sonuç: **gerçek cihazda/emülatörde çalıştırma bu ortamda yapılamadı.** Esas teslimat olan analyze+test yeşil;
  gerçek Android/iOS cihazda ilk çalıştırma hâlâ yapılmadı — bir sonraki oturumda gerçek donanımla denenmeli.

### P0 — yazıldı, doğrulanmadı
- [x] İskelet, tema (lacivert, açık/koyu), Ayarlar (`Cfg`, test başında kilitli kopya)
- [x] Telemetri: `Tel` ayrıştırma, `Hub` (Hz, 2 s kopma, bozuk/kayıp paket), `SimTel` (6 senaryo + elle CHG/salla), `BleTel` (tarama, MTU, notify, otomatik yeniden bağlanma)
- [x] Kamera (`camera`) + ArUco (`opencv_dart`, ayrı isolate, en yeni kare politikası); kayıt sırasında kare akışı (`startVideoRecording(onAvailable:)`)
- [x] Homografi, ölçek kalibrasyonu, ön yön, ters yerleşim uyarısı, telefon kımıldadı uyarısı
- [x] Takip: titreşim bastırma (0,6 s pencere + histerezis), durumlar (statik/hareket/dönüş/toparlanma/düştü), yön (ileri/geri/sol/sağ)
- [x] Değerlendirme: 4 görev, otomatik bitiş, zaman aşımı, kanıt yetersizliği
- [x] Kayıt: video + `log.csv` (10 Hz) + `result.json`, SHA-256 karma zinciri, doğrulama, kesintili kayıt mühürleme
- [x] Ekranlar: ana, bağlantı, kurulum sihirbazı, görev seçimi, canlı test (iz haritası), sonuç, geçmiş (paylaş), ayarlar
- [x] Birim testleri: `test/core_test.dart`

### Doğrulanması gereken riskli noktalar
- `opencv_dart`/`dartcv4` API kullanımı Dart düzeyinde `flutter analyze` ile tip olarak doğrulandı (derleme hatası yok),
  ANCAK native Android/iOS derlemesi (gerçek APK/IPA) bu ortamda Android SDK ve Xcode eksik olduğu için hiç denenmedi.
- `camera` paketinde kayıt sırasında `onAvailable` kare akışı (Android/iOS) — gerçek cihazda denenmedi.
- `flutter_blue_plus` 1.x'te tutuldu (2.x `connect()` için lisans parametresi istiyor); `pub get` 1.36.8'i çözdü.
- Doğrulandı (dokümantasyondan): `ArucoDetector.detectMarkers` → `(VecVecPoint2f, VecI32, VecVecPoint2f)`, `ArucoDictionary.predefined(PredefinedDictionaryType.DICT_4X4_50)`, `camera` `startVideoRecording(onAvailable:)` kayıt sırasında kare akışı.
- Kamera önizleme en-boy oranı / yönü — gerçek cihazda denenmedi.
- **Sıradaki iş:** gerçek bir Android telefon (veya Mac'e Xcode/CocoaPods kurup iOS) üzerinde `flutter run -d <cihaz>`
  ile ilk gerçek derleme + çalıştırma denemesi.

### P1 — yapılacak
- [x] PDF rapor (DejaVu Sans gömülü, iz haritası + eğim grafiği + hash bilgisi) — `lib/core/rec/pdf.dart`
- [x] Ö5 oturumu (başlatılan her deneme kalıcı, 4/4, özet tablo + PDF) — `lib/core/o5.dart`, `lib/ui/o5page.dart`
- [x] Jüri/sunum modu (tam ekran, yatay, büyük rakamlar; çıkış: uzun bas) — `lib/ui/jury.dart`
- [x] Jüri notu (zincire `note` girdisi, hüküm değişmez)
- [ ] Rapor detayında video oynatıcı

### P2
- [ ] Yedek mod: zemin işaretçisiz (solvePnP)
- [ ] Kutu işaretçisi (ID 6) ile kutu düşme tespiti
- [ ] Video dosyasından analiz

### İlk gerçek robot denemesinden sonra ayarlanacak [AYAR]
`markH` (işaretçi yüksekliği), `spdOn/spdOff`, `omOn/omOff`, `recOn/recOff`, `fallTilt`, `driftMax`, `dirTol`, `dockPos/dockYaw/dockTilt`, zaman aşımları.

### Ekiple teyit edilecek
- `docs/ROBOT_VERI_SOZLESMESI.md` (UUID'ler, JSON alanları, `tmax`)
- Jüri test alanına zemin işaretçisi yapıştırmaya izin veriyor mu?
- Bütünleşik görevde 5 s bekleme başta mı hedefte mi?
- İşaretçinin robotun üst katında yeri (ilaç kutusuyla çakışmamalı)
