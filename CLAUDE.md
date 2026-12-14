# CLAUDE.md — bu repoda çalışan ajan için bağlam

Bu dosya, projenin claude.ai sohbetinde alınan kararları özetler. Yeni bir oturumda önce bunu, sonra `PROGRESS.md`'yi oku.

## Proje
- YTÜ EEF Çok Disiplinli Tasarım Projesi (BLM4991, Grup 83): "İki Tekerlekli Ev İçi Hasta Destek Robotu".
- Bu repo yalnızca **Modül D: mobil izleme ve değerlendirme uygulaması** (Bilgisayar Müh. kısmı). Robot, eldiven ve şarj istasyonunu diğer bölümler yapıyor; robot henüz yapım aşamasında.
- Puan: Ö4 (20 puan, 4 madde × 5) doğrudan bu uygulamaya bağlı; Ö5'te "mobil uygulama sonuç kaydı üretir".
- Tarihler: sonuç raporu 25.12.2026, proje pazarı (jüri önünde canlı gösterim) 06.01.2027.
- Ayrıntılı gereksinimler: `docs/GELISTIRME_PROMPTU.md` (şartname §5.2 özeti dahil).

## Alınmış kararlar
- **Flutter**, Android + iOS (geliştirici Mac kullanıyor; gösterim telefonu kesin değil).
- **Robot → telefon:** BLE notify, 1 Hz, JSON. Format: `docs/ROBOT_VERI_SOZLESMESI.md` (öneri; robot ekibi teyit edecek). Kodda tek yer: `lib/core/ble/spec.dart`.
- **Kamera takibi:** QR değil **ArUco DICT_4X4_50**. ID 0 robot üstü (8 cm, ID 5 yedek), ID 1–4 zemin köşeleri (7 cm; 1 sol arka, 2 sağ arka, 3 sol ön, 4 sağ ön). Basılı sayfa: `docs/CDTP_ArUco_Isaretleri.pdf`.
- **Yükseklik düzeltmesi:** robot işaretçisi yerden yüksekte → yer homografisi mesafeyi büyütür. Düz zeminde bu, kameranın altındaki nokta etrafında sabit oranlı büyütmedir; kurulumdaki **100 cm ölçek kalibrasyonu** tek katsayıyla tam düzeltir (Python ile sayısal doğrulandı).
- **Robot olmadan çalışma:** `SimTel` (sahte telemetri) + kamera simülasyonu; bu kayıtlar `sim=true` ve "SİMÜLASYON" filigranlı.
- **Değiştirilemezlik:** video + log.csv + result.json, SHA-256 karma zinciri (`ledger.jsonl`); hükmü değiştiren UI/API yok.
- `flutter_blue_plus` 1.x'te tutuldu (2.x `connect()` lisans parametresi istiyor).

## Durum
- Kod **Flutter'ın kurulamadığı bir ortamda yazıldı; hiç derlenmedi.** İlk iş: `flutter create . --org edu.ytu.cdtp --project-name cdtp_eval --platforms android,ios`, `dart run tool/setup.dart`, `flutter pub get`, `flutter analyze`, `flutter test`; çıkan hataları düzelt, cihazda çalıştır.
- En riskli yerler: `lib/core/cam/det.dart` (opencv_dart API), `lib/core/cam/cam.dart` (kayıt sırasında kare akışı), kamera önizleme yönü.
- Yapılacaklar ve [AYAR] eşikleri: `PROGRESS.md`.

## Geliştiricinin tercihleri
- Arayüz ve dokümanlar **Türkçe**.
- Kod içi isimler **kısa ve sade** (`Tel`, `Trk`, `Judge`, `Rec`, `Cfg`, `dist`, `yaw`); uzun isimlendirme yok.
- Kısayol anlatırken **Mac kısayolları** (Cmd).
- Commit'leri küçük ve açıklayıcı tut; her aşama sonunda `PROGRESS.md`'yi güncelle.
