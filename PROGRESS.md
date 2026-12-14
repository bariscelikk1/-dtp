# PROGRESS

> Yeni bir geliştirme oturumunda önce bu dosyayı okuyun. Geliştirme promptu: `docs/GELISTIRME_PROMPTU.md`.

## Durum (14.12.2026)

Kod, Flutter kurulamayan bir ortamda yazıldı: **henüz derlenmedi ve cihazda denenmedi.**
Geometri matematiği (homografi, ölçek düzeltmesi, açı, ters yerleşim kontrolü) Python ile sayısal olarak doğrulandı.
İlk iş: Mac'te `flutter create` + `dart run tool/setup.dart` + `flutter analyze` + `flutter test`, çıkan derleme hatalarını düzeltmek.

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
- `opencv_dart` API'si (`ArucoDetector.create`, `detectMarkers` dönüş tipi, `Mat.fromList`) — sürüme göre isimler farklı olabilir.
- `camera` paketinde kayıt sırasında `onAvailable` kare akışı (Android/iOS).
- `flutter_blue_plus` 1.x'te tutuldu (2.x `connect()` için lisans parametresi istiyor).
- Doğrulandı (dokümantasyondan): `ArucoDetector.detectMarkers` → `(VecVecPoint2f, VecI32, VecVecPoint2f)`, `ArucoDictionary.predefined(PredefinedDictionaryType.DICT_4X4_50)`, `camera` `startVideoRecording(onAvailable:)` kayıt sırasında kare akışı.
- Kamera önizleme en-boy oranı / yönü.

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
