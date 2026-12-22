# ÇDTP Değerlendirici

YTÜ EEF Çok Disiplinli Tasarım Projesi (BLM4991, Grup 83) — *İki Tekerlekli Ev İçi Hasta Destek Robotu* — **Modül D: mobil izleme ve değerlendirme** uygulaması (Flutter, Android + iOS).

Uygulama:
1. Robottan BLE ile **şarj ve eğim** bilgisini 1 Hz alıp canlı gösterir (Ö4-1),
2. Robotun üstündeki **ArUco işaretçisini** kamerayla takip edip hareket durumu ve yönü çıkarır (Ö4-2),
3. Seçilen görevi **otomatik** geçti/kaldı olarak değerlendirir (Ö4-3),
4. Video + zaman damgalı log + sonucu **SHA-256 karma zinciriyle** mühürler; sonuç elle değiştirilemez (Ö4-4).

Robot olmadan da çalışır: **simülasyon modu** (sahte telemetri) ve **kamera simülasyonu** (sahte robot hareketi).

## Kurulum (Mac)

```bash
# 1) Flutter kurulu değilse: https://docs.flutter.dev/get-started/install/macos
flutter doctor                       # Xcode + Android Studio uyarılarını giderin

# 2) Platform klasörlerini üret (repo yalnız lib/ içerir)
cd -dtp
flutter create . --org edu.ytu.cdtp --project-name cdtp_eval --platforms android,ios
dart run tool/setup.dart             # kamera + Bluetooth izinlerini ekler
flutter pub get

# 3) Testler
flutter test

# 4) Telefona yükle (USB ile bağlı)
flutter devices
flutter run -d <cihaz-id> --release
```

- **Android:** Telefonda Geliştirici seçenekleri → USB hata ayıklama açık olmalı.
- **iPhone:** `open ios/Runner.xcworkspace` → Runner → Signing & Capabilities → Team olarak Apple ID'nizi seçin (ücretsiz hesapta uygulama 7 günde bir yeniden yüklenir). iPhone'da Ayarlar → Genel → VPN ve Cihaz Yönetimi'nden geliştiriciye güvenin.
- `opencv_dart` ilk derlemede OpenCV ikili dosyalarını indirir; ilk derleme uzun sürebilir.
- Android minSdk hatası alırsanız `android/app/build.gradle(.kts)` içinde `minSdk = 24` yapın.

Kısayollar: Xcode'da çalıştır **Cmd+R**, durdur **Cmd+.**; VS Code'da komut paleti **Cmd+Shift+P**.

## Kullanım

1. **Robot Bağlantısı:** Gerçek robot için "Robotu tara → Bağlan"; robot yoksa "Simülasyonu başlat". Simülasyonda elle CHG anahtarı ve "Salla" düğmesi var.
   - **Wi-Fi ile:** telefon ve robot aynı ağdayken adrese `robot.local` ya da robotun IP'sini yazıp "Wi-Fi ile bağlan". Uygulama yalnız veri okur. Robot henüz `bat` ve `chg` göndermediği için pil ve şarj “—” görünür, şarj görevi başlatılamaz.
2. **Kurulum** (bir kez, test alanında):
   - Telefonu tripodla sabitle (yüksek ve aşağı dik bakış).
   - `docs/CDTP_ArUco_Isaretleri.pdf` %100 ölçekle basılır. ID 1 sol arka, 2 sağ arka, 3 sol ön, 4 sağ ön köşeye; ID 0 robotun üst katına yere paralel.
   - Köşe merkezleri arası genişlik/derinliği gir → "İşaretçileri ölç".
   - Robotun ön yönünü seç.
   - **Ölçek kalibrasyonu:** robotu yerde 100 cm aralıklı A ve B noktalarına koyup kaydet. (İşaretçi yerden yüksekte olduğundan kamera mesafeyi büyük ölçer; bu adım bunu **tam olarak** düzeltir — düz zeminde yükseklik etkisi kameranın altındaki nokta etrafında sabit oranlı bir büyütmedir.)
   - Şarj/Bütünleşik görevler için robotu istasyona yerleştirip **"Şarj konumunu öğret"**.
3. **Test Başlat:** görev seç → ön koşullar yeşil → **Testi Başlat** → (otomatik ya da **Testi Bitir**) → sonuç.
4. **Geçmiş:** mühürlü kayıtlar, paylaşım. **Ayarlar → Kayıtları Doğrula** zinciri kontrol eder.

## Klasörler

```
lib/core/ble     telemetri: sözleşme, BLE, simülasyon, Hub (Hz, kopma)
lib/core/cam     kamera + ArUco algılama (OpenCV yalnız burada, ayrı isolate)
lib/core/geo     homografi, ölçek, takip ve hareket/yön sınıflandırması (saf Dart)
lib/core/judge   dört görevin değerlendirme motoru (saf, deterministik)
lib/core/rec     kayıt, SHA-256 karma zinciri
lib/core/st.dart uygulama durumu + test yaşam döngüsü
lib/ui           ekranlar
docs/            robot veri sözleşmesi, işaretçi PDF'i, geliştirme promptu
esp32_ornek/     robot ekibi için örnek BLE yayın kodu
```

## Varsayımlar ve sınırlamalar

- Eşik değerleri ([AYAR]) gerçek robotla ilk denemeden sonra Ayarlar'dan ayarlanmalı (bkz. `PROGRESS.md`).
- Telemetri 1 Hz olduğundan şarj başlangıç anı ±1 s belirsizdir; kısa sallanmaları `tmax` alanı yakalar.
- Kutu durumu şimdilik otomatik doğrulanmıyor (jüri gözlemi); "insan müdahalesi yok" şartı uygulamayla ölçülemez.
- Karma zinciri değişikliği **tespit eder** (tamper-evident); mutlak güvenlik garantisi değildir.
- Zemin işaretçilerine jüri izin vermezse yedek mod (yalnız robot işaretçisi) henüz yok — bkz. `PROGRESS.md`.
