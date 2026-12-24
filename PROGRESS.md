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
- [x] Geçmiş ekranında filtre (Tümü/Geçti/Kaldı, simülasyon dahil/hariç) — `lib/ui/hist.dart`
- [x] Sonuç ekranında "Olaylar" listesi (kopma, telefon kımıldadı, izleme kaybı, kayıt başlama) — `lib/ui/result.dart`
- [ ] Rapor detayında video oynatıcı
- [ ] Rapor detayında uygulama-içi eğim/hız–zaman grafiği (şu an yalnız PDF'te eğim–zaman var; bkz. aşağıdaki gap analizi)
- [ ] Geçmiş listesinde kayıt başına "doğrulama rozeti" (bkz. gap analizi — maliyet/performans nedeniyle ertelendi)

### P2
- [ ] Yedek mod: zemin işaretçisiz (solvePnP)
- [ ] Kutu işaretçisi (ID 6) ile kutu düşme tespiti
- [ ] Video dosyasından analiz

## 15.12.2026 — Gap analizi (şartname/doküman ↔ kod karşılaştırması)

Cihaz/derleme gerektirmeyen, saf Dart/doküman odaklı bir gözden geçirme yapıldı: `docs/GELISTIRME_PROMPTU.md`,
`docs/ROBOT_VERI_SOZLESMESI.md`, `CLAUDE.md` ve tüm `lib/` satır satır okunup gereksinimlerle karşılaştırıldı.
Her değişiklikten sonra `flutter analyze` (0 sorun) ve `flutter test` çalıştırıldı; **21/21 test geçiyor**
(önceki 14 + bu turda eklenen 7 yeni test). `test/core_test.dart` ve `test/sim_demo_test.dart`'taki mevcut
hiçbir test gevşetilmedi/silinmedi.

### Uygulanan düzeltmeler (düşük risk, saf Dart/doküman)

- **(e) Eksik zorunlu test — §11:** "Aynı logdan yeniden değerlendirme aynı sonucu verir" testi yoktu → eklendi
  (`test/core_test.dart`, grup "Yeniden değerlendirme ve mimari").
- **(e) Eksik zorunlu test — §9/§11:** "UI'ın hükmü değiştiremediğini doğrulayan mimari test" yoktu → eklendi:
  `lib/ui/*.dart` kaynak metni taranıp hiçbirinin `RecWrite`, `.seal(` veya `Judge(` çağırmadığı doğrulanıyor
  (gerçek bir mimari ihlali olsa bu test onu yakalar; bugün hepsi temiz).
- **(e) Eksik zorunlu test — §11:** "1,9 s ve 2,1 s telemetri boşluğu; bozuk JSON; seq atlaması" `Hub` üzerinde
  ayrı test edilmiyordu (yalnız dolaylı/duman testi vardı) → `FakeClock` ile 4 yeni `Hub` testi eklendi.
- **(b) Kusurlu/yarım — §7.3 [ŞART]:** "İşaretçi > 1 s kaybolursa 'izleme kaybı' olayı" tanımlıydı ama hiçbir
  yerde loglanmıyordu → `Run._tick` içine `izleme_kaybi` olay kaydı eklendi (`lib/core/st.dart`); `Trk.lost()`
  eşiğini (c.lostS) kullanıyor, geçiş anında (yalnız bir kez) tetikleniyor.
- **(a) Eksik teslimat — §13 madde 4:** `docs/KABUL_LISTESI.md` **hiç yoktu** → oluşturuldu: Ö4'ün 4 maddesi ve
  Ö5 için satır satır "nasıl doğrulanır / simülasyonla mı gerçek robotla mı" tablosu.
- **(b) Kusurlu/yarım — §10 ekran 7:** "Geçmiş: liste, **filtre**, doğrulama rozeti" — filtre hiç yoktu →
  `lib/ui/hist.dart`'a Tümü/Geçti/Kaldı segmentli filtre + "Simülasyon dahil" anahtarı eklendi.
- **(b) Kusurlu/yarım — §10 ekran 6/7:** "Sonuç ... olaylar" gösterimi yoktu (yalnız PDF'te vardı) →
  `lib/ui/result.dart`'a "Olaylar" listesi eklendi (kopma, telefon kımıldadı, izleme kaybı vb. Türkçeleştirilmiş).
- **(d) Ölü kod:** `Judge.chgAtStart` alanı hesaplanıp hiç okunmuyordu → kaldırıldı.
- `docs/KABUL_LISTESI.md` ve bu bölüm birbirine referans verir; ileride tutarlı güncellenmeli.

### İncelenip "gerçek sorun değil" denen noktalar (dokunulmadı, gerekçeli)

- `Floor.robot()` içinde `apply(h,p) * k` ölçek düzeltmesinin orijini (0,0) etrafında yapıldığı, oysa yorumun
  "kameranın altındaki nokta" dediği ilk bakışta tutarsız görünüyor. Türetmeyle doğrulandı: hükme giren tüm
  büyüklükler (net mesafe, yol, sapma, dock'a göre konum/alan) **farklar**dır ve aynı formülle hesaplanan
  referans noktalarına (Dock dahil) göre alınır; sabit ofset farklarda sadeleşir. Yalnız UI'daki "Konum" mutlak
  gösterimi hafifçe kaymış olabilir ama hükme girmiyor — düzeltme gerekmiyor.
- `St.teachDock()`, şartnamenin "kamerada iki dokunuşla istasyon tanımlama" betimlemesinden farklı olarak robotu
  fiziksel olarak istasyona koyup "Şarj konumunu öğret" ile öğretiyor. Bu, §4.2'nin serbest bıraktığı bir
  tasarım kararı ve README "Kullanım" bölümünde zaten doğru şekilde anlatılıyor — tutarsızlık değil.
- `Judge._chgDone`: `chgAt` bazen `arrAt`'tan önce ölçülebilir (şarj teması, "yerleşme" debounce'ından önce
  başlayabilir); bu normal/beklenen durumda hükmü **doğru** şekilde geçti yapıyor. Yalnız çok uç bir senaryoda
  (chg sinyali gerçek temastan çok önce, yanlışlıkla tetiklenirse) `lag` negatif olup eşiği her zaman geçebilir.
  Gerçek donanımda CHG sinyali teması gerektirdiğinden olasılığı düşük; `Judge`'ı (hükmü üreten en kritik sınıf)
  test kapsamı olmadan bu uç durum için değiştirmek riskli bulundu → **değiştirilmedi**, not olarak bırakıldı.
- Ana ekranda ayrı bir "Sunum Modu" düğmesi yok (§10 ekran 1 listesinde var); jüri modu bunun yerine canlı test
  ekranındaki slideshow simgesinden açılıyor. Jüri modu zaten seçili bir göreve bağlı çalıştığından (büyük
  rakamlarla gösterilecek bir test olmadan anlamı yok), bu mantıklı bir yer; düşük değerli/düşük öncelikli
  bir gezinme tutarsızlığı olarak bırakıldı.
- Ayarlar ekranında açık/koyu tema için elle anahtar yok; `MaterialApp` `theme`/`darkTheme` ile **sistemi
  otomatik takip ediyor**, yani hem açık hem koyu tema zaten çalışıyor. Elle geçiş [EKİP] tasarım notunda
  (§10) listelense de işlevsel bir eksiklik değil — düşük öncelik, eklenmedi.
- Geçmiş listesinde her kayıt için "doğrulama rozeti" eklenmedi: mevcut `Ledger.verify()` tüm zinciri (ve
  video dahil tüm dosyaların SHA-256'sını) baştan hesaplıyor; bunu listedeki her öğe için otomatik/eager
  çağırmak büyük video dosyalarıyla UI'yı kilitleyebilir. Öneri: ileride liste öğesine "doğrula" düğmesi
  (istek üzerine, tek kayıt) eklensin — şimdilik eklenmedi.
- Uygulama-içi eğim–zaman / hız–zaman grafiği Sonuç ekranına eklenmedi (yalnız PDF raporda eğim–zaman +
  iz haritası var). Görsel `CustomPainter` eklemek bu ortamda (cihazda render edilemiyor) görsel doğrulama
  yapılamadan risk taşıdığı için ertelendi; PDF zaten bu bilgiyi karşılıyor.

### Değişmeyen kararlar
Android+iOS platform kararı, pubspec sürümleri (`flutter_blue_plus` 1.x dahil), `CLAUDE.md`/`PROGRESS.md`
kararlarının hiçbiri bu turda değiştirilmedi.

### İlk gerçek robot denemesinden sonra ayarlanacak [AYAR]
`markH` (işaretçi yüksekliği), `spdOn/spdOff`, `omOn/omOff`, `recOn/recOff`, `fallTilt`, `driftMax`, `dirTol`, `dockPos/dockYaw/dockTilt`, zaman aşımları.

### Ekiple teyit edilecek
- `docs/ROBOT_VERI_SOZLESMESI.md` (UUID'ler, JSON alanları, `tmax`)
- Jüri test alanına zemin işaretçisi yapıştırmaya izin veriyor mu?
- Bütünleşik görevde 5 s bekleme başta mı hedefte mi?
- İşaretçinin robotun üst katında yeri (ilaç kutusuyla çakışmamalı)

## Wi-Fi ve APK (22.12.2026)
- `wifi` dalı: robotun web sunucusundan telemetri (`lib/core/ble/wifi_tel.dart`), pil/şarj isteğe bağlı.
- APK GitHub Actions ile derleniyor (`.github/workflows/apk.yml`); analiz, testler ve release derlemesi geçti.
- Açık: telefonda ve gerçek robotla denenmedi. Robot CHG göndermediği için şarj ve bütünleşik görev geçemez.
- Düzeltildi: telemetri kopunca ve kısa CHG darbesinde artık GEÇTİ yok; ölçek kalibrasyonu zorunlu; kamera kaydı hatası takibi durdurmuyor; zincirde olmayan kayıt yakalanıyor; BLE izin akışı (cihazda denenmedi).
- Açık: APK imza anahtarı her derlemede değişiyor.
- İkinci tur: veri kopması (> gapS) artık KALDI; ölçek/ön yön değişince şarj konumu silinir; kamera simülasyonu kendi şarj konumunu kullanır. Açık: zincir sonu + result.json birlikte silinirse ve sonradan eklenen video yakalanmıyor.
- Üçüncü tur: çift başlatma, motor/arıza ve telefon kımıldaması ön koşulu, Ö5 oturumu geri yükleme, kamera izni/önizleme, kayıtta fazla dosya denetimi, PDF jüri notu ve ölçek, uygulama adı. Sanal Android’de statik denge simülasyonu GEÇTİ.
- Şartnameden eksik: kamera üstünde kutu/yön oku/iz, geçmişte video ve grafik, işaretçisiz yedek mod, Ayarlar’da sim/gerçek anahtarı.

## Kamera ve kutu (22.12.2026, akşam)
- Eklendi: kamera bindirmesi, kutu takibi (ID 6), kayıt ayrıntısı, yedek mod, simülasyon ve tema ayarı.
- Kritik düzeltme: camera 0.11 kayıt sırasında kare akışını kesiyordu; 0.12.2'ye geçildi, desteklemeyen telefonda video bırakılıp takip sürüyor.
- Uçtan uca deneme `ekran` dalında: sanal Android kamerasına `tool/ekran/robot.mp4` verilir.
- Açık: gerçek telefon ve gerçek robotla denenmedi; yatay tutuşta bindirme gerçek cihazda bakılmalı; robot `chg`/`bat` göndermiyor; zincirin sonu, kayıt klasörüyle birlikte tamamen silinirse yakalanamaz.
- Jüri testinde komut eldivenden verilmeli (şartname §5.1: telefondan elle komut kabul edilmez).

## Canlı Takip (24.12.2026, sürüm 0.2.0)
- `lib/ui/watch.dart`: test ve robot bağlantısı olmadan kamera, iz, harita, konum, yön, mesafe. Kayıt tutmaz.
- Sanal telefon kamerasında 100 cm hareket 100,2 cm ölçüldü. Gerçek telefonda denenecek.

## Kumanda (0.3.0)
- `lib/ui/drive.dart` (ekran), `lib/core/ble/ctl.dart` (komutlar): robotun web sayfasındaki kontrol artık uygulamada. Aynı API; robot kodu değişmedi.
- Robotu ağda bulma (`findBot`): son adres, 192.168.4.1, denge-sadik.local, robot.local, sonra yerel ağdaki tüm adresler.
- Güvenlik: parmak kalkınca, ekrandan çıkınca, uygulama arkaya geçince `stop`; veri 1,8 s donarsa sürüş kesilir; durdurma cevapsız kalırsa tekrar dener ve uyarır.
- `test/ctl_test.dart` + `test/fake_bot.dart`: robot sunucusunun taklidiyle 11 test. Gerçek robotta denenecek.
- Ö testlerinde sürüş eldivenden olmalı; Kumanda hazırlık, deneme ve yedek içindir.
- 24.12 robot kodu (DengeGPIO_Sadik): robotun kendi ağı `Denge-Sadik` (192.168.4.1) hep açık, ayrıca kayıtlı hotspot'a bağlanır. Eldiven modu (`mode hand`) panelden açılıyor ve kumanda kalp atışı 2,5 s kesilince robot bu moddan çıkıyor; bu yüzden uygulama test ekranında da kalp atışını sürdürür.
- Robotun kodunda pil (GPIO36) ve dock (GPIO39) pinleri tanımlı ama okunmuyor: `Pil.h` eki hazırlandı (kablo bağlanınca açılacak).

## Kısa kurulum
- Robottaki ID 0'ın yerden yüksekliği bir kez yazılınca (`St.markZ`) ölçek, kamera yüksekliğinden hesaplanır (`Floor.kFor`); 100 cm adımı isteğe bağlı kaldı. Sayısal deneme (1500 rastgele konum, odak 0,66–0,90): 100 cm'de ortalama 0,3, en çok 1,4 cm hata. Gerçek telefonda doğrulanacak.
- Robotun ön yönü yeni kurulumda korunur; yeni yerde yalnız köşeler dizilip ölçülür.
- 0.3.1: robot test sırasında bilinmeyen bir moda (ör. yanaşma) geçerse uygulama `stop` göndermez, kalp atışını sürdürür.
- Yanaşma kodu (DengeGPIO_Sadik_Yanasma): `dock on` ile başlar, mod `drive` görünür, durum yalnız konsol günlüğünde. `Ctl.docking` bunu günlükten ve eldiven→sürüş geçişinden anlar; uygulama yanaşmayı kesmez. Oturma kontağı G23'e taşındı, şarj sinyali G39'da kaldı (`Pil.h`).
