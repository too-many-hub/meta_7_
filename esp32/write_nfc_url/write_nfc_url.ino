// meta_7_: NFC brelokga (NTAG213/215/216) havola yozadigan ESP32 + RC522 namunasi.
//
// Kutubxona (Arduino IDE -> Library Manager): MFRC522 (miguelbalboa)
// Ulanish (meta7_nfc bilan bir xil):
//   SDA/SS -> GPIO5, SCK -> GPIO18, MOSI -> GPIO23, MISO -> GPIO19, RST -> GPIO22
//   3.3V -> 3V3, GND -> GND
//
// Ishlatish: sketch ni ESP32 ga yuklang, Serial Monitor (115200) ni oching,
// brelokni RC522 ga tekkizing. Eski havola o'chiriladi, yangi URL yoziladi va
// qayta o'qib tekshiriladi.
// Keyin telefonni brelokga tekkinganda brauzer shu havolani ochadi.
//
// Muhim: brelok qulflangan (read-only) bo'lmasligi kerak.

#include <SPI.h>
#include <MFRC522.h>

#define SS_PIN 5
#define RST_PIN 22

// Yoziladigan havola. "https://" ni NDEF prefiks (0x04) bilan qisqartiramiz.
const char *URL = "https://github.com/too-many-hub/meta_7_/releases/latest";
const char *URL_REST = "github.com/too-many-hub/meta_7_/releases/latest";

MFRC522 rfid(SS_PIN, RST_PIN);
bool done = false;

String uidString() {
  String s = "";
  for (byte i = 0; i < rfid.uid.size; i++) {
    if (rfid.uid.uidByte[i] < 0x10) s += "0";
    s += String(rfid.uid.uidByte[i], HEX);
  }
  s.toUpperCase();
  return s;
}

// Eski yozuvni o'chirish: NTAG ning barcha foydalanuvchi sahifalarini (4..39) nol bilan to'ldiramiz.
// Shundan keyin eski havola o'qilmaydi.
bool eraseOld() {
  byte zero[4] = {0, 0, 0, 0};
  for (byte page = 4; page < 40; page++) {
    MFRC522::StatusCode st = rfid.MIFARE_Ultralight_Write(page, zero, 4);
    if (st != MFRC522::STATUS_OK) {
      Serial.print("Tozalash xatosi, sahifa ");
      Serial.print(page);
      Serial.print(", kod: ");
      Serial.println((int)st);
      return false;
    }
    delay(5);
  }
  return true;
}

// NDEF URI yozuvini TLV ko'rinishida quramiz: 03 LEN [D1 01 LEN 55 04 URL_REST] FE + padding
size_t buildNdef(byte *out) {
  size_t n = strlen(URL_REST);
  size_t payloadLen = 1 + n;          // 0x04 prefiks + matn
  size_t recLen = 4 + payloadLen;     // sarlavha (D1 01 LEN 55) + payload
  size_t i = 0;

  out[i++] = 0x03;                    // NDEF TLV
  out[i++] = (byte)recLen;            // uzunlik (255 dan kichik)
  out[i++] = 0xD1;                    // MB | ME | SR | TNF=well-known
  out[i++] = 0x01;                    // tur uzunligi
  out[i++] = (byte)payloadLen;        // payload uzunligi
  out[i++] = 0x55;                    // tur: 'U' (URI)
  out[i++] = 0x04;                    // prefiks: "https://"
  memcpy(out + i, URL_REST, n);
  i += n;
  out[i++] = 0xFE;                    // TLV tugashi
  while (i % 4 != 0) out[i++] = 0x00; // 4 baytga to'ldirish (sahifa o'lchami)
  return i;
}

bool writeUrl() {
  // 1) Avval eski havolani o'chiramiz.
  if (!eraseOld()) return false;
  Serial.println("Eski yozuv o'chirildi.");

  // 2) Yangi havolani yozamiz.
  byte buf[160];
  size_t len = buildNdef(buf);

  for (size_t off = 0; off < len; off += 4) {
    byte page = 4 + off / 4;          // NTAG da foydalanuvchi xotirasi 4-sahifadan boshlanadi
    MFRC522::StatusCode st = rfid.MIFARE_Ultralight_Write(page, buf + off, 4);
    if (st != MFRC522::STATUS_OK) {
      Serial.print("Yozish xatosi, sahifa ");
      Serial.print(page);
      Serial.print(", kod: ");
      Serial.println((int)st);
      return false;
    }
    delay(10);
  }

  // Qayta o'qib tekshiramiz (Ultralight uchun o'qish MIFARE_Read orqali bo'ladi).
  byte rb[18];
  for (size_t off = 0; off < len; off += 4) {
    byte page = 4 + off / 4;
    byte sz = sizeof(rb);
    MFRC522::StatusCode st = rfid.MIFARE_Read(page, rb, &sz);
    if (st != MFRC522::STATUS_OK || memcmp(rb, buf + off, 4) != 0) {
      Serial.print("Tekshirish xatosi, sahifa ");
      Serial.println(page);
      return false;
    }
  }
  return true;
}

void setup() {
  Serial.begin(115200);
  delay(200);
  SPI.begin(18, 19, 23, SS_PIN);
  rfid.PCD_Init();
  delay(50);
  Serial.println("meta_7_ NFC URL yozuvchi tayyor. Brelokni tekkizing...");
}

void loop() {
  if (done) {
    delay(300);
    return;
  }
  if (!rfid.PICC_IsNewCardPresent()) {
    delay(50);
    return;
  }
  if (!rfid.PICC_ReadCardSerial()) {
    delay(50);
    return;
  }

  Serial.print("UID: ");
  Serial.println(uidString());
  Serial.print("Karta turi: ");
  Serial.println(rfid.PICC_GetTypeName(rfid.PICC_GetType(rfid.uid.sak)));

  if (rfid.PICC_GetType(rfid.uid.sak) != MFRC522::PICC_TYPE_MIFARE_UL) {
    Serial.println("Bu brelok NTAG/Ultralight emas yoki o'qilmadi. Boshqa brelokni tekkizing.");
  } else if (writeUrl()) {
    Serial.print("Yozildi: ");
    Serial.println(URL);
    Serial.println("Endi telefonni brelokga tekkizing.");
    done = true;
  } else {
    Serial.println("Yozilmadi. Brelok qulflangan yoki mos emas bo'lishi mumkin.");
  }

  rfid.PICC_HaltA();
  rfid.PCD_StopCrypto1();
  delay(1000);
}
