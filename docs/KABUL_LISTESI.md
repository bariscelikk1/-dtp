# Kabul Listesi — Ö4 ve Ö5

> `docs/GELISTIRME_PROMPTU.md` §13 teslimatı. Ö4'ün dört maddesine ve Ö5'e birebir eşlenmiş kontrol
> listesi. Her satırda nasıl doğrulanacağı ve "simülasyonla doğrulandı / gerçek robotla doğrulanacak"
> ayrımı belirtilir. Kod referansları bu dosyada tutarlı kalsın diye verilmiştir.

## Ö4-1 — Kablosuz iletişim; şarj ve eğim canlı; 1 Hz

| Madde | Nasıl doğrulanır | Durum |
|---|---|---|
| BLE tarama, bağlanma, kesme | `lib/ui/conn.dart` → "Robotu tara" / "Bağlantıyı kes"; `lib/core/ble/ble_tel.dart` | **Simülasyonla doğrulandı** (SimTel aynı arayüz). Gerçek robotla doğrulanacak. |
| Şarj % ve eğim canlı gösterim | `ConnPage` ve `Tasks` ekranlarında `Big('Şarj'...)`, `Big('Eğim'...)` | Simülasyonla doğrulandı. |
| 1 Hz veri + ölçülen Hz göstergesi | `Hub.hz` (son 10 s pencere), `lib/core/ble/tel.dart` | Simülasyonla doğrulandı (`SimTel` 1 Hz gönderir). Gerçek robotla MTU/paket boyu doğrulanacak. |
| 2 sn'den uzun kopma tespiti ve kaydı | `Hub._onRaw`/`Gap`, test: `test/core_test.dart` grup "Hub (bağlantı kopması, kayıp paket)" | **Birim testle doğrulandı** (1,9 s sayılmaz / 2,1 s sayılır sınır testi, 15 Aralık 2026 eklendi). Ayrıca `Scn.drop` ile duman testinde dolaylı doğrulandı. |
| Bozuk/kayıp paket uygulamayı çökertmez, sayılır | `Tel.parse` (null döner), `Hub.bad/lost`, test: `Telemetri` ve "Hub" grupları | Birim testle doğrulandı (bozuk JSON + `seq` atlaması sınır testleri dahil). |
| Robot bağlantı kopunca yeniden yayın | Robot firmware sorumluluğu, bkz. `docs/ROBOT_VERI_SOZLESMESI.md` kural 2 | **Gerçek robotla doğrulanacak** (uygulama tarafı: otomatik yeniden bağlanma `BleTel`). |

## Ö4-2 — Hareket ve yön bilgisi kameradan, anlık

| Madde | Nasıl doğrulanır | Durum |
|---|---|---|
| ArUco algılama (DICT_4X4_50), isolate, en yeni kare | `lib/core/cam/det.dart` | Dart tipi/analiz doğrulandı; **gerçek cihazda native derleme ve algılama henüz denenmedi** (bkz. PROGRESS.md). |
| Zemin homografisi, ölçek kalibrasyonu (100 cm) | `lib/core/geo/hom.dart`, `St.setScale` | Matematik Python ile sayısal doğrulandı + `Homografi` birim testleri. Gerçek kurulumla doğrulanacak. |
| Hareket durumu: statik/hareket/dönüş/toparlanma/düştü | `lib/core/geo/trk.dart` `Trk._classify` | Birim testle doğrulandı (`Takip` grubu). |
| Yön: ileri/geri/sol/sağ | `Trk._classify` dir hesabı | Birim testle doğrulandı. |
| Titreşim bastırma (histerezis) | `Trk._window`/`_classify` (hold süreleri) | Birim testle doğrulandı ("Yerinde salınan robot statik denge kalır"). |
| Telefon kımıldadı uyarısı (> 2 cm) | `St._onMarks` | Kod incelemesiyle doğrulandı; gerçek kurulumla sahada doğrulanacak. |
| İşaretçi > 1 s kaybolunca "izleme kaybı" olayı | `Run._tick` (`izleme_kaybi` olayı) | Kod incelemesiyle doğrulandı (15 Aralık 2026 eklendi). **Birim testi henüz yok** — bkz. PROGRESS.md. |
| ≥ 15 fps hedefi (kayıt açıkken) | `lib/core/cam/cam.dart`, `Cam.fps` | **Gerçek cihazda doğrulanacak**; bu ortamda ölçülemedi. |

## Ö4-3 — Seçilen göreve göre otomatik geçti/kaldı

| Madde | Nasıl doğrulanır | Durum |
|---|---|---|
| 4 görev, eşiklerin test başında kilitlenmesi | `Cfg.snap()`, `St.start` | Birim testle ve kod incelemesiyle doğrulandı. |
| Statik Denge: 30 s ±2 s, sapma ≤ driftMax | `Judge.finish` (Task.stat) | Birim testle doğrulandı. |
| Robot Yönlendirmesi: 80–120 cm, yön toleransı | `Judge.finish` (Task.yon) | Birim testle doğrulandı (79,9/80/120/120,1 cm sınırları). |
| Şarj Etme: yerleşme + ≤ 5 s içinde şarj | `Judge._dock`/`_chgDone` | Birim testle doğrulandı (4,9 s / 5,5 s sınırı). |
| Bütünleşik Görev: hedefe git → bekle → bölgeye gir → yerleş → şarj | `Judge.feed` (Task.but, `stage` makinesi) | Uçtan uca demo testiyle doğrulandı (`test/sim_demo_test.dart`). |
| Düşme her görevde anında kaldı | `Judge.feed` (`fell` kontrolü, erken `return true`) | Birim testle doğrulandı. |
| Kanıt yetersizse (görünürlük düşük) sessizce geçti verilmez | `Judge.finish` `izleme` kriteri | Birim testle doğrulandı ("Görünürlük düşükse kanıt yetersiz"). |
| Aynı logdan yeniden değerlendirme aynı sonucu verir | `Judge` saf/deterministik tasarım | **Birim testle doğrulandı** (15 Aralık 2026 eklendi: "Yeniden değerlendirme ve mimari" grubu). |
| Başlat butonu ön koşullar sağlanmadan pasif | `St.canStart`/`checks` | Kod incelemesiyle doğrulandı. |

## Ö4-4 — Video/zaman damgalı kayıt, otomatik rapor, elle değiştirilemez

| Madde | Nasıl doğrulanır | Durum |
|---|---|---|
| "Testi Başlat" = t0, video kaydı başlar | `St.start`, `Run.go` | Kod incelemesiyle doğrulandı; gerçek kayıtla (video dosyası) sahada doğrulanacak. |
| `records/<id>/`: video.mp4, log.csv (10 Hz), result.json | `lib/core/rec/rec.dart` | Kod incelemesiyle doğrulandı. |
| SHA-256 karma zinciri (`ledger.jsonl`) | `lib/core/rec/ledger.dart` | Birim testle doğrulandı ("Tek bayt değişikliği yakalanır"). |
| "Kayıtları Doğrula" ekranı | `lib/ui/settings.dart` | Kod incelemesiyle doğrulandı. |
| Hükmü değiştiren/silen ekran veya fonksiyon yok (mimari) | `RecRead` salt okunur; UI yalnızca okuma arayüzü kullanır | **Statik mimari testle doğrulandı** (15 Aralık 2026 eklendi: `lib/ui/*.dart` dosyaları `RecWrite`/`.seal(`/`Judge(` çağırmaz). |
| Jüri notu yalnız ek girdi, hükmü etkilemez | `lib/ui/result.dart` `_note`, `Ledger.add(kind:'note')` | Kod incelemesiyle doğrulandı. |
| Kesintili kayıt "kaldı" olarak mühürlenir | `Recs.sealOrphans` | Kod incelemesiyle doğrulandı. |

## 22 Aralık 2026 eklemeleri (şartname §5.2: taşınan eşyanın durumu hükme girer)

| Madde | Nasıl doğrulanır | Durum |
|---|---|---|
| İlaç kutusu takibi (ID 6), kayarsa/kaybolursa KALDI | `Judge._box`, `docs/CDTP_Kutu_Isareti.pdf` | Birim testle ve sanal telefon kamerasıyla doğrulandı. Gerçek robotla doğrulanacak. |
| Önizlemede robot kutusu, yön oku, iz | `lib/ui/cam.dart` | Sanal telefon kamerasıyla (dikey) doğrulandı. |
| Kayıt sırasında takip sürer | `Cam.startRec`, `Cam.tryRec` | Sanal telefonda doğrulandı: 100 cm hareket 100,4 cm ölçüldü. |
| Kayıt ayrıntısı: video, eğim/hız grafiği, doğrulama rozeti | `lib/ui/detail.dart`, `Ledger.check` | Sanal telefonda doğrulandı. |
| Yedek mod (zemin işaretçisi yok) | `Floor.fromMarks` | Sanal telefonda 100 cm yerine 101,2 cm ölçüldü. |

## Ö5 — Bütünleşik görevin 4 bağımsız denemesi

| Madde | Nasıl doğrulanır | Durum |
|---|---|---|
| Her başlatılan deneme oturuma kalıcı yazılır; silinemez/seçilemez | `lib/core/o5.dart` `O5Store.add` | Kod incelemesiyle doğrulandı. |
| Tam 4 deneme, numaralar otomatik | `O5.full`, `lib/ui/o5page.dart` | Kod incelemesiyle doğrulandı. |
| Özet tablo + PDF (4/4, puan karşılığı bilgi amaçlı) | `lib/core/rec/pdf.dart` `makeO5Pdf` | Kod incelemesiyle doğrulandı. |

---

## Genel notlar

- "Simülasyonla doğrulandı" = `flutter test` birim testleri ve/veya `SimTel`/kamera simülasyonu ile
  cihaz bağımsız doğrulama. "Gerçek robotla doğrulanacak" = robot donanımı hazır olmadan
  doğrulanamayacak maddeler (BLE gerçek MTU/paket davranışı, kamera fps, ArUco algılamanın gerçek
  ışık/çözünürlükte başarımı).
- Bu liste `PROGRESS.md` ile birlikte okunmalı; [AYAR] eşiklerinin ilk robot denemesinden sonra
  ayarlanması gerektiği orada listelenir.
- Bu kabul listesi 15 Aralık 2026 tarihli kod gözden geçirmesiyle (gap analizi) oluşturulmuştur;
  o incelemede tespit edilip düzeltilen veya "yapılacak" olarak bırakılan maddeler için
  `PROGRESS.md` içindeki "15 Aralık 2026 — gap analizi" bölümüne bakın.
