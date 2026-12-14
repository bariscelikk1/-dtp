# YTÜ ÇDTP — Mobil Değerlendirme Uygulaması (Modül D) — Geliştirme Promptu v2

> Bu metni Mac'te çalışan bir kodlama ajanına (Claude Code) ver. Ajan uygulamayı aşama aşama yazar, derler, test eder. Robot henüz yapım aşamasında; uygulama **robot olmadan** tamamen geliştirilebilir ve denenebilir olmalı, robot hazır olunca yalnızca gerçek veriye bağlanacak.

---

## 0. Etiketler

- **[ŞART]** Resmî şartnamede yazan koşul. Değiştirilemez.
- **[EKİP]** Ekibin verdiği karar. Değiştirme.
- **[ÖNERİ]** Bu metnin önerisi. Gerekçeyle uyarlanabilir; uyarlarsan README "Varsayımlar"a yaz.
- **[AYAR]** Tahmini değer. Ayarlar ekranından değiştirilebilir olmalı; gerçek robotla ilk denemeden sonra ekip tarafından ayarlanacak.

---

## 1. Rol, bağlam, hedef

Sen kıdemli bir Flutter ve bilgisayarlı görü geliştiricisisin. YTÜ Elektrik-Elektronik Fakültesi Çok Disiplinli Tasarım Projesi (BLM4991, Grup 83) "İki Tekerlekli Ev İçi Hasta Destek Robotu" projesinin **Modül D (mobil izleme ve değerlendirme)** uygulamasını yazacaksın.

Telefon, robotun hareket alanını gören **sabit bir kamera** gibi çalışır. Uygulama:
1. Robottan BLE ile **şarj ve eğim** bilgisini alıp canlı gösterir,
2. Robotun üstündeki **ArUco işaretçisini** kamerayla takip ederek hareketini ve yönünü çıkarır,
3. Seçilen görevi **otomatik değerlendirip** geçti/kaldı verir,
4. Sonucu **sonradan değiştirilemez** biçimde kaydeder ve rapor üretir.

Puanlama [ŞART]: Ö4 (20 puan) dört maddeden oluşur, her madde ya 5 ya 0:
- **Ö4-1** Robotla kablosuz iletişim; şarj durumu ve eğim açısı canlı gösterilir; iletişim 1 Hz.
- **Ö4-2** Robotun hareket ve yön bilgisi kameradan tespit edilir ve anlık gösterilir.
- **Ö4-3** Arayüzden seçilen göreve göre başarı otomatik değerlendirilir.
- **Ö4-4** Her test video veya zaman damgalı kayıtla otomatik sonuç raporu üretir; sonuç sonradan elle "geçti" yapılamaz.

Ayrıca Ö5'te bütünleşik görev 4 bağımsız kez yapılır ve her denemede "mobil uygulama sonuç kaydı üretir".

**Öncelik: jüri önünde canlı gösterimde sorunsuz çalışmak.** Özellik sayısı değil güvenilirlik önemli. Teslim tarihleri: sonuç raporu 25 Aralık 2026, proje pazarı (canlı gösterim) 6 Ocak 2027.

---

## 2. Şartnamenin uygulamayla ilgili kısmı (§5.2) [ŞART]

- Test öncesi telefon, robotun hareket alanını görecek şekilde **sabit** konuma yerleştirilir; robot dengede ve hareketsizdir.
- Kullanıcı uygulamadan robotla kablosuz bağlantıyı doğrular; robottan **şarj ve eğim açısı** alınıp gösterilir. Bilgiler **1 Hz** alınır. Bağlantı uygulama çalışırken **2 sn'den fazla kopmamalıdır**.
- Kullanıcı arayüzden görevi seçer:

| Görev | Modül | Başarı metriği |
|---|---|---|
| Statik Denge | A | 30 sn dengede kalmak |
| Robot Yönlendirmesi | B | Doğru yön ve kat edilen mesafe (0,8–1,2 m) |
| Şarj Etme | C | Şarj başlangıcının 5 sn içinde tespit edilmesi |
| Bütünleşik Görev | E | İlaç kutusunun başarılı biçimde taşınması |

- Şarj olma durumu **kamera** (robotun istasyona göre konumu), **robotun eğimi** (istasyona yerleşme durumu) ve **pil düzeyi** ile ölçülür.
- **"Testi Başlat"** basıldığı an test süresinin başlangıç zaman damgasıdır ve **kamera kaydı başlar**.
- Görev sırasında konum ve hareket kameradan takip edilir; şarj ve eğim canlı gösterilir; **sayaç** ile süre ölçülür.
- Hareket bilgisi (**hareket ediyor, dönüyor, statik denge, toparlanma**) ve yön bilgisi (**ileri, geri, sağ, sol**) canlı gösterilir.
- Kullanıcı **"Testi Bitir"**e basar ya da uygulama tanımlı bitiş koşulunu **otomatik** algılayıp testi bitirir.
- Uygulama **süre (±2 s), kat edilen mesafe (0,8–1,2 m), hareket yönü, son konum, taşınan eşyanın durumu** ile geçti/kaldıyı **otomatik** verir.
- Sonuç; **video veya zaman damgalı kayıt, ölçülen değerler ve geçti/kaldı** ile birlikte **sonradan elle değiştirilemez** biçimde saklanır.
- Geliştirme ortamı, görüntü işleme algoritması ve rapor arayüzü serbesttir (§4.2).
- Bütünleşik görev akışı (§5.3): robot 5 s dengede bekler → eldivenle ~1 m ilerler ve yön değiştirir → yükü düşürmeden görevi tamamlar → istasyonun yaklaşma bölgesine gelir (istasyon merkezli 30 cm yarıçaplı, 90°'lik bölge) → otonom yerleşir → şarj otomatik başlar → uygulama kaydı ve sonucu üretir. Ö5 metni ise 5 s beklemeyi **hedef noktada** tarif eder. İkisini de ayarlanabilir yap; ekip jüriyle teyit edecek.
- Kutu düşerse ilgili test başarısızdır (§7).

---

## 3. Ekip kararları [EKİP]

- **Platform: Flutter**, tek kodla **Android ve iOS**. Geliştirici Mac kullanıyor; hangi telefonla gösterim yapılacağı henüz kesin değil, ikisinde de çalışmalı. README'de iki platform için kurulum ve telefona yükleme adımları olsun (Mac kısayollarıyla: Cmd).
- **Robot → telefon: BLE (notify), 1 Hz, JSON.** Robot firmware'ini ekipteki başka kişiler yazıyor (ESP32 + MPU6050). Uygulamanın beklediği veri formatını sen tanımlayıp robot ekibine kısa bir doküman olarak vereceksin (Bölüm 4).
- **Kamera takibi: ArUco, `DICT_4X4_50`** (QR değil). Ekibin bastığı sayfa hazır:
  - **ID 0**: robotun üst katına yere paralel yapıştırılan 8 cm işaretçi. **ID 5** yedeğidir, aynı rolde kabul et.
  - **ID 1–4**: test alanının köşelerine yere yapıştırılan 7 cm işaretçiler (1 sol arka, 2 sağ arka, 3 sol ön, 4 sağ ön). Kullanıcı köşe merkezleri arası mesafeleri (cm) girer; uygulama homografi ile piksel → cm dönüşümü yapar.
  - **Yedek mod**: jüri zemine işaretçi yapıştırılmasına izin vermezse, robot işaretçisinin bilinen boyutundan (8 cm) tahmini konum (solvePnP). Daha az hassas; ekranda ve raporda "yaklaşık ölçüm" etiketi taşır.
- Kod içi isimler **kısa, sade, anlaşılır** olacak (ör. `Tel`, `Trk`, `Judge`, `Rec`, `Cfg`; değişkenlerde `dist`, `yaw`, `t0`). Uzun ve karmaşık isimlendirme yok.
- Arayüz dili **Türkçe**; sayılar Türkçe biçimde (ondalık virgül).
- **İnternet yok**: ağ izni, hesap, sunucu, analitik yok. Tüm veri cihazda.

---

## 4. Robot veri sözleşmesi [ÖNERİ — robot ekibiyle teyit edilecek]

Bu değerleri kodda tek bir dosyada (`lib/core/ble/spec.dart`) tut, böylece robot ekibi farklı bir şey isterse tek yerden değişsin. Aynı içeriği robot ekibine verilecek `docs/ROBOT_VERI_SOZLESMESI.md` dosyasında 1 sayfalık sade bir anlatımla yaz.

| Öğe | Değer |
|---|---|
| Cihaz adı | `CDTP83-ROBOT` |
| Servis UUID | `cd7a0001-0083-4e5b-9c1d-7a3f0b5e2d10` |
| Telemetri karakteristiği | `cd7a0002-0083-4e5b-9c1d-7a3f0b5e2d10` (Read + Notify, UTF-8 JSON) |

Telemetri paketi, saniyede 1 kez, tek JSON (≤ 120 bayt):

```json
{"bat":87,"v":12.1,"chg":true,"tilt":-1.8,"tmax":3.2,"mode":"balance","seq":123}
```

| Alan | Anlam |
|---|---|
| `bat` | Pil yüzdesi (0–100) |
| `v` | Pil gerilimi (V) |
| `chg` | Şarj oluyor mu; **şarj modülünün donanım CHG sinyalinden** okunur |
| `tilt` | Anlık gövde eğimi (°), + öne eğik, 0 = dik |
| `tmax` | **Son 1 saniyedeki en büyük mutlak eğim (°)**. 1 Hz'te kaçabilecek ani sallantı ve düşmeleri yakalamak için. Eksikse `tilt` kullanılır. |
| `mode` | `idle`, `balance`, `recover`, `fault` |
| `seq` | Her pakette +1; kayıp paket tespiti |

Kurallar: zorunlu alanlar `bat`, `chg`, `tilt`, `seq`; bozuk paket uygulamayı çökertmez, sayaçlanır. Robot bağlantı kopunca hemen yeniden yayın (advertising) başlatmalı. JSON tek notify'a sığsın diye robot MTU'yu büyütmeli (ör. 185).

Ek olarak, robot ekibinin kendi kartını test edebilmesi için **örnek ESP32 Arduino kodu** yaz (`esp32_ornek/`): sahte değerler yayınlar. Arduino-ESP32 3.x'te BLE API'si değişti; güncel dokümantasyona göre doğrula, sürümü dosyanın başına yaz.

---

## 5. Robot olmadan çalışma [EKİP — zorunlu]

Robot yapım aşamasında. Uygulama baştan sona robot olmadan geliştirilip gösterilebilmeli:

- **Simülasyon modu (`SimTel`)**: gerçek BLE ile aynı arayüzü uygulayan sahte telemetri. Senaryolar: normal denge, şarja yerleşme, 2,5 s bağlantı kopması, sallanıp toparlanma, düşme, bozuk paket.
- **Masa testi**: yazdırılmış işaretçilerle (köşelerde ID 1–4, elde ID 0) canlı kamerayla tam akış.
- **Gerçek robota geçiş**: Ayarlar'da tek anahtar; kod değişikliği gerekmez.
- Simülasyonla üretilen her kayıt `sim = true` olarak mühürlenir ve ekranda/raporda **"SİMÜLASYON — resmî sonuç değildir"** filigranı taşır.

---

## 6. Öncelik sırası

Aşamalar bu sırayla. Bir aşama derlenip testleri geçmeden sonrakine geçme.

### P0 — Ö4'ün dört maddesi (mutlaka, önce bunlar)
1. **İskelet**: Flutter projesi, tema, yönlendirme, `Cfg`, `SimTel`.
2. **BLE**: tarama, bağlanma, notify, JSON ayrıştırma, canlı şarj/eğim, ölçülen Hz göstergesi, 2 s'yi aşan kopmaların tespiti ve kaydı, otomatik yeniden bağlanma, izinler (Android 12+ ve iOS).
3. **Kamera + ArUco**: algılama, kurulum (köşe işaretçileri, mesafe girişi, ölçek kalibrasyonu), robot konumu ve yönü, hareket durumu ve yön sınıflandırması, iz çizgisi.
4. **Değerlendirme**: dört görev, otomatik bitiş, otomatik geçti/kaldı.
5. **Kayıt**: video + zaman damgalı log + sonuç; değiştirilemezlik; sonuç ekranı.

### P1 — Rapor ve sunum
6. PDF rapor (Türkçe karakter destekli gömülü font), paylaşım.
7. Geçmiş testler listesi ve rapor detayı.
8. Ö5 oturumu: aynı bütünleşik görevin 4 denemesi ve özet tablosu.
9. Jüri/sunum modu: tam ekran, çok büyük rakamlar.

### P2 — Zaman kalırsa
- Kutu işaretçisi (ID 6) ile kutu düşme tespiti; istasyon işaretçisi (ID 7).
- Dama tahtası ile kamera kalibrasyonu; yedek modun iyileştirilmesi.
- Video dosyasından analiz modu.

---

## 7. Kamera takibi ayrıntıları

### 7.1 Teknoloji
- Önce küçük bir deneme (spike) ile şunları doğrula ve README "Teknik Seçimler"e yaz:
  - ArUco algılamanın Flutter'da **hem Android hem iOS'ta** nasıl çalışacağı (ör. `opencv_dart` paketinin `ArucoDetector` desteği; olmazsa yerel OpenCV + platform kanalı).
  - **Kamera kaydı ile kare analizinin aynı anda** yapılıp yapılamayacağı (`camera` paketinin kayıt sırasında kare akışı desteği). Yapılamıyorsa alternatifi seç ve gerekçesini yaz.
  - Ezberden paket API'si yazma; güncel dokümantasyondan doğrula, sürümleri `pubspec.yaml`'da sabitle.
- **Mimari**: OpenCV yalnızca işaretçi algılamada kullanılır (kare → `{id, 4 köşe}`). Homografi, konum, filtreleme, sınıflandırma ve değerlendirme **saf Dart**'ta; böylece sahte veriyle birim test edilebilir.
- Algılama arka planda (isolate) çalışır; işlemci meşgulse eski kareler atılır. Hedef: kayıt açıkken **≥ 15 fps**.

### 7.2 Koordinatlar ve ölçek
- Başlangıç ID 1'in merkezi; x: 1→2, y: 1→3; birim cm. Kullanıcı genişlik (1–2 arası) ve derinlik (1–3 arası) girer.
- Zemin işaretçilerinden **homografi** (piksel → cm) hesapla; kurulumda 30 kare medyanıyla gürültüyü bastır ve kilitle.
- **Yükseklik etkisi [önemli]**: robot işaretçisi yerde değil, robotun üst katında (`h` cm yükseklikte). Yere göre kurulmuş homografi bu yüzden robotun hareketini **olduğundan büyük** ölçer; bu 0,8–1,2 m kontrolünü bozabilir. Çözüm **[EKİP]**:
  - **Ana yöntem — ölçek kalibrasyonu (kurulumda zorunlu adım)**: robot, yere metreyle işaretlenmiş **100 cm aralıklı iki noktaya** sırayla konur (ya da robot yüksekliğinde bir kutuya yapıştırılmış işaretçi ile yapılır). Uygulama ölçtüğü mesafeyi gösterir ve **ölçek katsayısını** hesaplar. Katsayı kurulum profiline ve her rapora yazılır; test başladıktan sonra değiştirilemez.
  - Kurulum ekranında "telefonu yüksek ve dik açıyla yerleştir" önerisi (yükseklik etkisini küçültür).
  - `h` değeri (robot işaretçi yüksekliği, cm) Ayarlar'da tutulur; varsayılan **15 cm [AYAR]** — ekip robotu ölçüp girecek.
- **Telefon kımıldadı uyarısı**: test sırasında görünen köşe işaretçileri kayarsa (> 2 cm) uyarı ver ve olayı logla.

### 7.3 Hareket ve yön sınıflandırması
- Dengeleyen robot sürekli ileri-geri salınır; bu titreşim "hareket ediyor" diye algılanmamalı. Kısa bir pencere (≈ 0,6 s) üzerinden net yer değiştirme ve açı değişimi kullan, durum geçişlerinde histerezis uygula.
- Durumlar (öncelik sırasıyla): **düştü** > **toparlanma** > **dönüyor** > **hareket ediyor** > **statik denge**.
  - Hareket ediyor / dönüyor: pencere hızı ve açısal hız eşiklerine göre [AYAR].
  - Toparlanma: telemetride `tmax` ≥ 6° veya `mode == recover` [AYAR].
  - Düştü: `tmax` ≥ 30° veya `mode == fault` [AYAR].
- Yön: hareket ediyorken başlangıç yönüne göre **İleri/Geri**; dönüyorken **Sol/Sağ** (yukarıdan bakışta saat yönü = sağ).
- **Robotun ön yönü**: işaretçinin hangi kenarının robotun önünde olduğu kurulumda bir kez seçilir (0/90/180/270°).
- Kat edilen mesafe: başlangıç → son nokta **net yer değiştirme** (hükümde bu kullanılır) ve yol uzunluğu (bilgi). Hangisinin hükme gireceği Ayarlar'dan değiştirilebilir.
- İşaretçi ≤ 0,3 s kaybolursa tahminle devam; > 1 s ise "izleme kaybı" olayı.

---

## 8. Görevler ve değerlendirme

Ortak kurallar:
- "Testi Başlat" anı = t0 (monotonik saat + duvar saati); video kaydı başlar; sayaç çalışır.
- Test "Testi Bitir", otomatik bitiş koşulu veya zaman aşımıyla biter.
- **Düşme** her görevde anında **kaldı**.
- Gerekli veri yoksa (ör. robot işaretçisi sürenin büyük bölümünde görünmedi) sonuç **kaldı** ve gerekçe "kanıt yetersiz". Hiçbir durumda sessizce "geçti" verilmez.
- **Eşikler** Ayarlar'dan değiştirilebilir; test başladığı anda anlık görüntüleri alınıp **kilitlenir** ve rapora yazılır.
- Değerlendirme motoru **saf ve deterministik** olmalı: aynı log her zaman aynı sonucu verir. Saat dışarıdan verilir (testte sahte saat).
- Başlat butonu ön koşullar sağlanmadan pasif: kurulum tamam, robot işaretçisi görünüyor, telemetri taze (< 2 s), robot dengede.

| Görev | Geçti koşulu | Otomatik bitiş |
|---|---|---|
| **Statik Denge** | 30 s (−2 s tolerans) boyunca düşme yok; başlangıçtan sapma ≤ 30 cm [AYAR] | t0 + 30 s |
| **Robot Yönlendirmesi** | Kullanıcı önceden yön seçer (İleri/Geri). Net yer değiştirme 80–120 cm; hareket yönü seçilen yönle uyumlu (sapma ≤ 25° [AYAR]); düşme yok | Robot ≥ 30 cm gidip 3 s durunca; zaman aşımı 45 s [AYAR] |
| **Şarj Etme** | Kurulumda istasyon konumu tanımlanır (kamera görüntüsünde iki dokunuş: istasyon merkezi ve yaklaşma yönü). Robot istasyon konumuna (tolerans [AYAR]) ve beklenen eğime gelir; `chg = true` bu varıştan sonra **≤ 5 s** içinde gelir | Şarj 3 s doğrulanınca; zaman aşımı 60 s [AYAR] |
| **Bütünleşik Görev** | Sırayla: (başta bekleme, bilgi) → ~1 m hedefe gitme (80–120 cm) → hedefte 5 s bekleme → yaklaşma bölgesine giriş → istasyona yerleşme → ≤ 5 s içinde şarj. Hangi aşamada kaldığı rapora yazılır | Şarj 3 s doğrulanınca; zaman aşımı 180 s [AYAR] |

Notlar:
- Şarj başlangıç anı 1 Hz örnekleme nedeniyle ±1 s belirsizdir; raporda belirt.
- Kutu durumu P0'da otomatik doğrulanmaz; raporda "kutu durumu otomatik doğrulanmadı (jüri gözlemi)" notu yer alır. P2'de ID 6 ile otomatikleşir. **Kutu durumunu elle girme alanı olmasın.**
- "İnsan müdahalesi olmadan" şartı uygulamayla ölçülemez; bu jüri gözlemidir, raporun "Sınırlamalar" kısmına yaz.

---

## 9. Kayıt ve değiştirilemezlik [ŞART: sonuç sonradan elle değiştirilemez]

Her test için `records/<id>/` klasörü:
- `video.mp4` (sessiz),
- `log.csv`: 10 Hz zaman damgalı satırlar (zaman, telemetri, konum, açı, hız, durum, yön, mesafe, olay),
- `result.json`: görev, hüküm, her kriter (ölçülen değer, eşik, ✓/✗, gerekçe), metrikler, eşik anlık görüntüsü, kalibrasyon (ölçek katsayısı dahil), cihaz ve uygulama sürümü, dosyaların SHA-256 özetleri.

Değiştirilemezlik:
- Her kayıt bir **SHA-256 karma zinciri**ne (`ledger.jsonl`) eklenir: her girdi bir öncekinin hash'ini içerir.
- Ayarlar'da **"Kayıtları Doğrula"**: zinciri ve dosya özetlerini yeniden hesaplar; bozulma varsa hangi kaydın bozulduğunu gösterir.
- **Hükmü değiştiren, kaydı silen veya düzenleyen hiçbir ekran ya da fonksiyon yoktur.** UI kayıtlara yalnızca okuma arayüzüyle erişir; hükmü yalnızca değerlendirme motoru üretir. Bunu bir mimari testle doğrula.
- Jüri notu veya kronometre değeri yalnızca **ek not** olarak zincire eklenir, hükmü etkilemez.
- Uygulama test sırasında kapanırsa yarım kayıt "kesintili — kaldı" olarak mühürlenir.
- Raporda dürüst sınır: bu yapı **değişikliği tespit eder** (tamper-evident); mutlak güvenlik garantisi değildir.

---

## 10. Ekranlar ve tasarım

Tasarım **[EKİP]**: resmî ama güzel ve modern. Akademik/mühendislik sunumuna uygun, sade; lacivert ana renk, nötr yüzeyler, tek vurgu rengi; yeşil = geçti/bağlı, kırmızı = kaldı/hata, kehribar = uyarı (renk yanında mutlaka ikon/metin). Açık ve koyu tema. Büyük, okunur, titremeyen rakamlar (tabular figures). Fontlar uygulamaya gömülü ve Türkçe karakter destekli. Uygulama adı **"ÇDTP Değerlendirici"**, alt başlık "YTÜ ÇDTP — Hasta Destek Robotu · Modül D · Grup 83". Kurum logosu uydurma.

Ekranlar:
1. **Ana ekran**: durum çipleri (Robot bağlantısı, Kamera, Kurulum, Simülasyon); büyük butonlar: Test Başlat, Kurulum, Geçmiş, Sunum Modu, Ayarlar.
2. **Bağlantı**: tarama, cihaz listesi, bağlan/kes; canlı şarj %, şarj oluyor, eğim, gerilim, mod; **ölçülen Hz**; kopma günlüğü; simülasyon anahtarı.
3. **Kurulum sihirbazı**: telefonu sabitleme rehberi → köşe işaretçileri algılama → mesafe girişi → **ölçek kalibrasyonu (100 cm)** → robot işaretçisi ve ön yön → istasyon tanımı → özet ve kilit. Her adımda canlı kamera ve bindirmeler.
4. **Görev seçimi**: dört kart (görev, başarı ölçütü, bitiş koşulu); seçince ön koşul kontrol listesi.
5. **Canlı test**: kamera önizlemesi üzerinde robot kutusu, yön oku ve **iz çizgisi**; büyük sayaç; durum (Hareket ediyor / Dönüyor / Statik denge / Toparlanma) ve yön (İleri / Geri / Sağ / Sol) rozetleri; konum, mesafe, açı, şarj, eğim, bağlantı ve Hz; göreve özel ilerleme; **Testi Başlat / Testi Bitir**.
6. **Sonuç**: dev **GEÇTİ / KALDI**; kriter listesi (✓/✗, değer, eşik, gerekçe); iz haritası; kayıt kimliği; PDF ve Paylaş (P1).
7. **Geçmiş ve rapor detayı** (P1): liste, filtre, doğrulama rozeti; detayda grafikler (eğim–zaman, hız–zaman), olaylar, video.
8. **Ö5 oturumu** (P1): tam 4 deneme, numaralar otomatik, denemeler silinemez; özet tablo.
9. **Ayarlar**: gruplu eşikler (test sırasında kilitli), simülasyon/gerçek robot anahtarı, robot işaretçi yüksekliği, yedek mod, tema, "Kayıtları Doğrula", sürüm.
10. **Sunum/jüri modu** (P1): tam ekran, yatay, çok büyük rakamlarla bağlantı, şarj, eğim, hareket+yön, sayaç; test bitince dev GEÇTİ/KALDI.

---

## 11. Kod düzeni ve test

- Katmanlar: BLE (`TelSrc` arayüzü: `BleTel`, `SimTel`) → kamera/algılama → geometri ve takip (saf Dart) → değerlendirme (`Judge`) → kayıt (`Rec`, `Ledger`) → UI. Durum yönetimi: Riverpod veya eşdeğeri; UI'da iş mantığı yok.
- Birim testleri (sahte veriyle), en az:
  - Homografi ve ölçek katsayısıyla mesafe hesabı (bilinen kamera geometrisiyle üretilmiş sahte köşeler).
  - Sınıflandırma: salınan ama yerinde duran robot "statik denge" kalır; ileri, geri, sağ ve sol doğru tespit edilir.
  - Dört görevin geçti/kaldı senaryoları ve sınırlar (79,9 / 80 / 120 / 120,1 cm; 4,9 / 5,0 / 5,1 s).
  - 1,9 s ve 2,1 s telemetri boşluğu; bozuk JSON; `seq` atlaması.
  - Karma zinciri: tek bayt değişikliği yakalanır.
  - UI'ın hükmü değiştiremediğini doğrulayan mimari test.
  - Aynı logdan yeniden değerlendirme aynı sonucu verir.
- Her aşama sonunda: `flutter analyze` temiz, `flutter test` yeşil, Android debug derlemesi başarılı; Mac'te iOS derlemesi (`flutter build ios --no-codesign`) denenir. Derlenemeyen bir şeyi "çalışıyor" diye sunma.

---

## 12. Çalışma şekli

- **Uzun bir iş; tek oturumda bitmeyebilir.** Proje kökünde `PROGRESS.md` tut: bitirilen aşamalar, yarım kalanlar, sıradaki adım, alınan kararlar. Her aşama sonunda güncelle. Yeni bir oturumda **önce `PROGRESS.md`'yi oku** ve oradan devam et.
- Belirsiz noktalarda durup sorma; makul varsayım yap ve README "Varsayımlar"a yaz.
- "TODO" bırakılmış çalışmayan ekran, her zaman geçti dönen değerlendirme gibi sahte çözümler kabul edilmez. Bitiremediğini açıkça listele.
- Hata çıktığında kök nedeni düzelt; testi gevşeterek geçirme.

---

## 13. Teslimatlar

1. Çalışan Flutter projesi (Android ve iOS ayarları, izinler dahil).
2. `README.md`: Mac'te kurulum (Flutter, Xcode, Android Studio), Android'e ve iPhone'a yükleme adımları, işaretçi basma ve test alanı kurulumu, simülasyon modunun kullanımı, Teknik Seçimler, Varsayımlar, Sınırlamalar.
3. `docs/ROBOT_VERI_SOZLESMESI.md` ve `esp32_ornek/` (robot ekibi için).
4. `docs/KABUL_LISTESI.md`: Ö4'ün dört maddesine birebir eşlenmiş kontrol listesi; her satırda nasıl doğrulanacağı ve "simülasyonla doğrulandı / gerçek robotla doğrulanacak" ayrımı.
5. `PROGRESS.md` son hali: tamamlananlar, eksikler, ilk gerçek robot denemesinden sonra ayarlanması gereken [AYAR] değerleri listesi.
