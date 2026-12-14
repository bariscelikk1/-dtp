// ÇDTP Grup 83 — Robot telemetri ÖRNEĞİ (yalnızca test amaçlı, sahte değerler)
// Kart: ESP32 (38 pin). Arduino-ESP32 çekirdeği 3.x ile yazıldı (2.x ile de derlenmeli).
// Gerçek robotta: bat/v pil gerilim bölücüden, chg şarj modülünün CHG hattından
// (BC547 üzerinden, yalnızca OKUNUR), tilt MPU6050'den gelir.
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLE2902.h>

#define NAME "CDTP83-ROBOT"
#define SVC  "cd7a0001-0083-4e5b-9c1d-7a3f0b5e2d10"
#define TEL  "cd7a0002-0083-4e5b-9c1d-7a3f0b5e2d10"
// #define CHG_PIN 34   // gerçek robotta: şarj modülü CHG sinyali
// #define CHG_ACTIVE LOW

BLECharacteristic *tel;
bool on = false;
uint32_t seq = 0;
float tmax = 0;

class Cb : public BLEServerCallbacks {
  void onConnect(BLEServer *s) override { on = true; }
  void onDisconnect(BLEServer *s) override {
    on = false;
    BLEDevice::startAdvertising();   // KURAL: kopunca hemen yeniden yayın
  }
};

void setup() {
  Serial.begin(115200);
  BLEDevice::init(NAME);
  BLEDevice::setMTU(185);            // KURAL: JSON tek pakete sığsın
  BLEServer *srv = BLEDevice::createServer();
  srv->setCallbacks(new Cb());
  BLEService *svc = srv->createService(SVC);
  tel = svc->createCharacteristic(TEL,
      BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_NOTIFY);
  tel->addDescriptor(new BLE2902());
  svc->start();
  BLEAdvertising *adv = BLEDevice::getAdvertising();
  adv->addServiceUUID(SVC);
  adv->setScanResponse(true);
  BLEDevice::startAdvertising();
}

void loop() {
  static uint32_t last = 0;
  // tmax: son 1 saniyedeki en büyük |eğim|. Gerçek robotta denge döngüsünde güncelleyin.
  float tilt = 1.5f * sinf(millis() / 700.0f);
  tmax = max(tmax, fabsf(tilt));

  if (millis() - last >= 1000) {     // KURAL: 1 Hz
    last = millis();
    seq++;
    int bat = 80;
    float v = 12.1f;
    bool chg = (millis() / 20000) % 2;   // sahte: 20 s'de bir değişir
    char buf[128];
    int n = snprintf(buf, sizeof(buf),
        "{\"bat\":%d,\"v\":%.2f,\"chg\":%s,\"tilt\":%.1f,\"tmax\":%.1f,\"mode\":\"balance\",\"seq\":%lu}",
        bat, v, chg ? "true" : "false", tilt, tmax, (unsigned long)seq);
    tel->setValue((uint8_t *)buf, n);
    if (on) tel->notify();
    Serial.println(buf);
    tmax = 0;
  }
  delay(5);
}
