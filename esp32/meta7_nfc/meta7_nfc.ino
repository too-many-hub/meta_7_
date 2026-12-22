// meta_7_ NFC turniket namunasi: ESP32 + MFRC522 (RC522) + RFID brelok
//
// Kutubxonalar (Arduino IDE -> Library Manager):
//   - MFRC522 (miguelbalboa)
//
// Ulanish (VSPI):
//   SDA/SS -> GPIO5, SCK -> GPIO18, MOSI -> GPIO23, MISO -> GPIO19, RST -> GPIO22
//   3.3V -> 3V3, GND -> GND
//
// Sozlamalarni to'ldiring. Keyin brelokni o'qib, UID ni ilovadagi o'quvchi NFC UID maydoniga yozing.

#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <SPI.h>
#include <MFRC522.h>

#define SS_PIN 5
#define RST_PIN 22

const char *WIFI_SSID = "WIFI_NOMI";
const char *WIFI_PASS = "WIFI_PAROLI";

const char *SUPABASE_URL = "https://fnufoytsfvrklrqncdii.supabase.co";
const char *SUPABASE_ANON_KEY = "SUPABASE_ANON_KEY";
const char *DEVICE_KEY = "QURILMA_KALITI";

MFRC522 rfid(SS_PIN, RST_PIN);
MFRC522::MIFARE_Key key;

bool ensureWifi() {
  if (WiFi.status() == WL_CONNECTED) return true;
  Serial.println("WiFi ulanmoqda...");
  WiFi.mode(WIFI_STA);
  WiFi.begin(WIFI_SSID, WIFI_PASS);
  unsigned long start = millis();
  while (WiFi.status() != WL_CONNECTED && millis() - start < 15000) {
    delay(300);
    Serial.print(".");
  }
  Serial.println();
  if (WiFi.status() == WL_CONNECTED) {
    // Ba'zi Wi-Fi/ISP DNS i Supabase manzilini noto'g'ri ko'rsatadi. Ochiq DNS ishlatamiz.
    WiFi.config(WiFi.localIP(), WiFi.gatewayIP(), WiFi.subnetMask(),
                IPAddress(1, 1, 1, 1), IPAddress(8, 8, 8, 8));
    delay(100);
  }
  return WiFi.status() == WL_CONNECTED;
}

String readUid() {
  String uid = "";
  for (byte i = 0; i < rfid.uid.size; i++) {
    if (rfid.uid.uidByte[i] < 0x10) uid += "0";
    uid += String(rfid.uid.uidByte[i], HEX);
  }
  uid.toUpperCase();
  return uid;
}

// Natija: "ok:in:ISM", "ok:out:ISM", "unknown" yoki "error"
String sendScan(const String &uid) {
  String url = String(SUPABASE_URL) + "/rest/v1/rpc/nfc_scan";
  String body = String("{\"p_device_key\":\"") + DEVICE_KEY + "\",\"p_uid\":\"" + uid + "\"}";

  // Wi-Fi sifati past bo'lsa TLS uzilishi mumkin. 3 marta urinamiz.
  int code = 0;
  String raw = "";
  for (int attempt = 1; attempt <= 3; attempt++) {
    if (!ensureWifi()) {
      Serial.println("WiFi ulanmagan, qayta urinish...");
      WiFi.disconnect();
      delay(1000);
      continue;
    }

    WiFiClientSecure client;
    client.setInsecure();  // Arduino uchun tezkor sozlash. Ishlab chiqarishda ildiz sertifikatini qo'ying.
    client.setTimeout(15000);

    HTTPClient http;
    http.setTimeout(15000);
    if (!http.begin(client, url)) {
      Serial.println("HTTP boshlanmadi");
      delay(800);
      continue;
    }

    http.addHeader("Content-Type", "application/json");
    http.addHeader("apikey", SUPABASE_ANON_KEY);
    http.addHeader("Authorization", String("Bearer ") + SUPABASE_ANON_KEY);

    code = http.POST(body);
    if (code > 0) raw = http.getString();
    http.end();

    if (code > 0) break;

    Serial.print("Urinish ");
    Serial.print(attempt);
    Serial.print("/3 xato: ");
    Serial.print(http.errorToString(code));
    Serial.print(" | WiFi holati: ");
    Serial.print(WiFi.status());
    Serial.print(" | signal: ");
    Serial.println(WiFi.RSSI());
    if (attempt < 3) delay(1000);
  }

  Serial.print("HTTP ");
  Serial.print(code);
  Serial.print(" -> ");
  Serial.println(raw);

  // Supabase JSON javobida bo'sh joylar bo'lishi mumkin ("kind": "in").
  // Solishtirishdan oldin ularni olib tashlaymiz.
  String response = raw;
  response.replace(" ", "");
  response.replace("\n", "");
  response.replace("\r", "");

  if (code != 200) return "error";
  if (response.indexOf("\"status\":\"ok\"") < 0) return "unknown";

  String kind = response.indexOf("\"kind\":\"in\"") >= 0 ? "in" : "out";

  // full_name ni ajratib olish
  String name = "";
  int idx = response.indexOf("\"full_name\":\"");
  if (idx >= 0) {
    idx += 13;
    int end = response.indexOf("\"", idx);
    if (end > idx) name = response.substring(idx, end);
  }
  return "ok:" + kind + ":" + name;
}

void setup() {
  Serial.begin(115200);
  delay(200);
  SPI.begin(18, 19, 23, SS_PIN);
  rfid.PCD_Init();
  for (byte i = 0; i < 6; i++) key.keyByte[i] = 0xFF;

  Serial.println("meta_7_ NFC turniket tayyor");
  if (ensureWifi()) {
    Serial.print("WiFi ulandi. IP: ");
    Serial.println(WiFi.localIP());
    Serial.print("Signal (RSSI): ");
    Serial.println(WiFi.RSSI());
    IPAddress serverIp;
    if (WiFi.hostByName("fnufoytsfvrklrqncdii.supabase.co", serverIp)) {
      Serial.print("Server IP: ");
      Serial.println(serverIp);
    } else {
      Serial.println("DNS xato: server nomi topilmadi");
    }
  } else {
    Serial.println("WiFi ulanmadi");
  }
}

void loop() {
  if (!rfid.PICC_IsNewCardPresent()) {
    delay(50);
    return;
  }
  if (!rfid.PICC_ReadCardSerial()) return;

  String uid = readUid();
  Serial.print("UID: ");
  Serial.println(uid);

  String result = sendScan(uid);
  if (result.startsWith("ok:in:")) {
    Serial.println("KIRDI: " + result.substring(6));
  } else if (result.startsWith("ok:out:")) {
    Serial.println("CHIQDI: " + result.substring(7));
  } else {
    Serial.println("Karta tanilmadi yoki xato");
  }

  rfid.PICC_HaltA();
  rfid.PCD_StopCrypto1();
  delay(1500);  // bir xil kartani takroriy o'qishni kamaytiradi
}
