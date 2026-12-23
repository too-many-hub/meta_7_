// meta_7_: NFC brelokga havola yozadigan ESP32 + RC522 sketchi.
//
// Qo'llab-quvvatlanadi:
//   - NTAG213/215/216 va MIFARE Ultralight (Type 2 NDEF)
//   - MIFARE Classic 1K (MAD1 + NDEF, NFC Forum formati)
//
// Kutubxona (Arduino IDE -> Library Manager): MFRC522 (miguelbalboa)
// Ulanish (meta7_nfc bilan bir xil):
//   SDA/SS -> GPIO5, SCK -> GPIO18, MOSI -> GPIO23, MISO -> GPIO19, RST -> GPIO22
//   3.3V -> 3V3, GND -> GND
//
// Ishlatish: sketch ni ESP32 ga yuklang, Serial Monitor (115200) ni oching,
// brelokni RC522 ga tekkizing. Eski havola o'chiriladi, yangi URL yoziladi va
// qayta o'qib tekshiriladi. Keyin telefonni brelokga tekkinganda brauzer
// shu havolani ochadi.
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

// MIFARE Classic uchun NFC Forum kalitlari (telefon shular bilan o'qiydi).
const byte KEY_MAD[6]  = {0xA0, 0xA1, 0xA2, 0xA3, 0xA4, 0xA5};
const byte KEY_NDEF[6] = {0xD3, 0xF7, 0xD3, 0xF7, 0xD3, 0xF7};

// Breloklar turli kalitlar bilan yozilgan bo'ladi. Sektor ochish uchun
// quyidagi kalitlarni navbat bilan uramiz (Key A va Key B).
struct KeyEntry {
  byte type;
  byte bytes[6];
  const char *name;
};
const KeyEntry KEYS[] = {
  { MFRC522::PICC_CMD_MF_AUTH_KEY_B, {0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF}, "Key B FF" },
  { MFRC522::PICC_CMD_MF_AUTH_KEY_A, {0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF}, "Key A FF" },
  { MFRC522::PICC_CMD_MF_AUTH_KEY_A, {0xD3, 0xF7, 0xD3, 0xF7, 0xD3, 0xF7}, "Key A NDEF" },
  { MFRC522::PICC_CMD_MF_AUTH_KEY_B, {0xD3, 0xF7, 0xD3, 0xF7, 0xD3, 0xF7}, "Key B NDEF" },
  { MFRC522::PICC_CMD_MF_AUTH_KEY_A, {0xA0, 0xA1, 0xA2, 0xA3, 0xA4, 0xA5}, "Key A MAD" },
  { MFRC522::PICC_CMD_MF_AUTH_KEY_B, {0xA0, 0xA1, 0xA2, 0xA3, 0xA4, 0xA5}, "Key B MAD" },
  { MFRC522::PICC_CMD_MF_AUTH_KEY_A, {0x00, 0x00, 0x00, 0x00, 0x00, 0x00}, "Key A 00" },
  { MFRC522::PICC_CMD_MF_AUTH_KEY_B, {0x00, 0x00, 0x00, 0x00, 0x00, 0x00}, "Key B 00" },
  { MFRC522::PICC_CMD_MF_AUTH_KEY_A, {0x12, 0x34, 0x56, 0x78, 0x9A, 0xBC}, "Key A 123456789ABC" }
};
int lastKeyIdx = -1;

// Sector Trailer: Key A (6) + Access Bits (3) + GPB (1) + Key B (6).
const byte TRAILER_MAD[16] = {
  0xA0, 0xA1, 0xA2, 0xA3, 0xA4, 0xA5, 0x78, 0x77, 0x88, 0xC1,
  0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
};
const byte TRAILER_NDEF[16] = {
  0xD3, 0xF7, 0xD3, 0xF7, 0xD3, 0xF7, 0x7F, 0x07, 0x88, 0x40,
  0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
};

String uidString() {
  String s = "";
  for (byte i = 0; i < rfid.uid.size; i++) {
    if (rfid.uid.uidByte[i] < 0x10) s += "0";
    s += String(rfid.uid.uidByte[i], HEX);
  }
  s.toUpperCase();
  return s;
}

// NDEF URI yozuvi: 03 LEN [D1 01 LEN 55 04 URL_REST] FE
// offset = yozuv boshlanadigan joy (Classic uchun 2 ta 00 oldin qo'yiladi).
size_t buildNdef(byte *out, size_t offset) {
  size_t n = strlen(URL_REST);
  size_t payloadLen = 1 + n;          // 0x04 prefiks + matn
  size_t recLen = 4 + payloadLen;     // sarlavha (D1 01 LEN 55) + payload
  size_t i = offset;

  out[i++] = 0x03;                    // NDEF Message TLV
  out[i++] = (byte)recLen;            // uzunlik (255 dan kichik)
  out[i++] = 0xD1;                    // MB | ME | SR | TNF=well-known
  out[i++] = 0x01;                    // tur uzunligi
  out[i++] = (byte)payloadLen;        // payload uzunligi
  out[i++] = 0x55;                    // tur: 'U' (URI)
  out[i++] = 0x04;                    // prefiks: "https://"
  memcpy(out + i, URL_REST, n);
  i += n;
  out[i++] = 0xFE;                    // TLV tugashi
  return i;
}

// NDEF yozuvi bir nechta blokdan iborat bo'lsa ham, yozib bo'lgach
// kartani qayta tanlaymiz (xato yoki HALT dan keyin kerak bo'ladi).
bool reselectCard() {
  rfid.PCD_StopCrypto1();
  rfid.PICC_HaltA();
  delay(20);
  byte atqa[2];
  byte atqaLen = sizeof(atqa);
  bool woke = (rfid.PICC_WakeupA(atqa, &atqaLen) == MFRC522::STATUS_OK);
  if (!woke) {
    if (!rfid.PICC_IsNewCardPresent()) return false;
  }
  return rfid.PICC_ReadCardSerial();
}

// ---------------- NTAG / MIFARE Ultralight ----------------

// Eski yozuvni o'chirish: 4..39 sahifalarni nol bilan to'ldiramiz.
bool eraseUltralight() {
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

bool writeUltralight() {
  if (!eraseUltralight()) return false;
  Serial.println("Eski yozuv o'chirildi.");

  byte buf[160];
  memset(buf, 0, sizeof(buf));
  size_t len = buildNdef(buf, 0);
  while (len % 4 != 0) buf[len++] = 0x00;   // 4 baytga to'ldirish

  for (size_t off = 0; off < len; off += 4) {
    byte page = 4 + off / 4;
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

  // Qayta o'qib tekshiramiz (Ultralight uchun o'qish MIFARE_Read orqali).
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

// ---------------- MIFARE Classic 1K ----------------

bool authBlock(byte block, byte keyType, const byte *keyBytes) {
  MFRC522::MIFARE_Key key;
  memcpy(key.keyByte, keyBytes, 6);
  return rfid.PCD_Authenticate(keyType, block, &key, &rfid.uid) == MFRC522::STATUS_OK;
}

bool writeBlock(byte block, const byte *data) {
  byte b[16];
  memcpy(b, data, 16);
  return rfid.MIFARE_Write(block, b, 16) == MFRC522::STATUS_OK;
}

bool readBlock(byte block, byte *out) {
  byte rb[18];
  byte sz = sizeof(rb);
  if (rfid.MIFARE_Read(block, rb, &sz) != MFRC522::STATUS_OK) return false;
  memcpy(out, rb, 16);
  return true;
}

// CRC-8 / MIFARE-MAD (init 0xC7, poly 0x1D).
byte madCrc8(const byte *data, size_t len) {
  byte crc = 0xC7;
  for (size_t i = 0; i < len; i++) {
    crc ^= data[i];
    for (byte b = 0; b < 8; b++) {
      crc = (crc & 0x80) ? (byte)((crc << 1) ^ 0x1D) : (byte)(crc << 1);
    }
  }
  return crc;
}

// Kalitlar ro'yxatini navbat bilan urinadi. Xato urinishdan keyin karta
// jim qoladi, shuning uchun har urinishdan oldin qayta tanlaymiz.
bool authAny(byte block) {
  lastKeyIdx = -1;
  for (size_t i = 0; i < sizeof(KEYS) / sizeof(KEYS[0]); i++) {
    if (authBlock(block, KEYS[i].type, KEYS[i].bytes)) {
      lastKeyIdx = (int)i;
      return true;
    }
    if (!reselectCard()) return false;
  }
  return false;
}

// Trailerning access baytlari (6..8) kerakli formatdami?
bool trailerAccessIs(byte trailerBlock, const byte *expected) {
  byte rb[16];
  if (!readBlock(trailerBlock, rb)) return false;
  return memcmp(rb + 6, expected + 6, 3) == 0;
}

// Sektor traileri kerakli formatda emas bo'lsa, uni yozadi. Avval joriy
// sessiya bilan, keyin kalitlar ro'yxati bilan (bo'sh kartada Key A = FF).
bool ensureTrailer(byte first, const byte *trailer) {
  if (trailerAccessIs(first + 3, trailer)) return true;
  if (writeBlock(first + 3, trailer)) return true;
  for (size_t i = 0; i < sizeof(KEYS) / sizeof(KEYS[0]); i++) {
    if (!reselectCard()) return false;
    if (authBlock(first, KEYS[i].type, KEYS[i].bytes) &&
        writeBlock(first + 3, trailer)) {
      return true;
    }
  }
  return false;
}

bool writeMifareClassic() {
  // 1) MAD (sektor 0): 1 va 2 sektorlar NDEF uchun (AID 03E1).
  byte mad[32];
  memset(mad, 0, sizeof(mad));
  mad[1] = 0x01;                      // Info byte
  mad[2] = 0x03; mad[3] = 0xE1;      // sektor 1 = NFC Forum NDEF
  mad[4] = 0x03; mad[5] = 0xE1;      // sektor 2 = NFC Forum NDEF
  mad[0] = madCrc8(mad + 1, 31);      // CRC

  // 2) NDEF oqimi: 00 00 + TLV + FE, keyin nol bilan to'ldiriladi.
  byte stream[96];
  memset(stream, 0, sizeof(stream));
  size_t len = buildNdef(stream, 2);
  size_t total = ((len + 47) / 48) * 48;   // 48 bayt = sektordagi 3 ta blok
  if (total > sizeof(stream)) {
    Serial.println("URL juda uzun.");
    return false;
  }
  size_t ndefSectors = total / 48;         // 1K uchun 2 ta sektor (1 va 2)

  // --- Sektor 0: MAD ---
  if (!authAny(1)) {
    Serial.println("Sektor 0 kaliti mos emas (notanish kalit bilan qulflangan).");
    return false;
  }
  Serial.print("Sektor 0 ochildi: ");
  Serial.println(KEYS[lastKeyIdx].name);
  if (!writeBlock(1, mad) || !writeBlock(2, mad + 16)) {
    Serial.println("MAD (sektor 0) yozilmadi (karta yozishga yopiq).");
    return false;
  }
  if (!ensureTrailer(0, TRAILER_MAD)) {
    Serial.println("Sektor 0 traileri yozilmadi (karta yozishga yopiq).");
    return false;
  }
  rfid.PCD_StopCrypto1();

  // --- 1 va 2 sektorlar: NDEF ma'lumoti ---
  for (size_t s = 0; s < ndefSectors; s++) {
    byte sector = (byte)(1 + s);
    byte first = sector * 4;
    if (!reselectCard() || !authAny(first)) {
      Serial.print("Sektor ");
      Serial.print(sector);
      Serial.println(" kaliti mos emas (notanish kalit bilan qulflangan).");
      return false;
    }
    Serial.print("Sektor ");
    Serial.print(sector);
    Serial.print(" ochildi: ");
    Serial.println(KEYS[lastKeyIdx].name);
    for (byte b = 0; b < 3; b++) {
      if (!writeBlock(first + b, stream + s * 48 + b * 16)) {
        Serial.print("Yozish xatosi, blok ");
        Serial.println(first + b);
        Serial.println("Karta yozishga yopiq (read-only) bo'lishi mumkin.");
        return false;
      }
    }
    // Eski NDEF traileri allaqachon to'g'ri bo'lsa, unga tegmaymiz:
    // Key A = D3F7D3F7D3F7 telefonda o'qish uchun kerak.
    if (!ensureTrailer(first, TRAILER_NDEF)) {
      Serial.print("Sektor ");
      Serial.print(sector);
      Serial.println(" traileri yozilmadi (karta yozishga yopiq).");
      return false;
    }
    rfid.PCD_StopCrypto1();
  }

  // --- Tekshirish: telefon o'qiydigan NFC Forum kalitlari bilan ---
  byte rb[16];
  if (!reselectCard() || !authBlock(1, MFRC522::PICC_CMD_MF_AUTH_KEY_A, KEY_MAD)) {
    Serial.println("Tekshirish: MAD kaliti mos emas.");
    return false;
  }
  if (!readBlock(1, rb) || memcmp(rb, mad, 16) != 0 ||
      !readBlock(2, rb) || memcmp(rb, mad + 16, 16) != 0) {
    Serial.println("Tekshirish: MAD mos emas.");
    return false;
  }
  rfid.PCD_StopCrypto1();

  for (size_t s = 0; s < ndefSectors; s++) {
    byte sector = (byte)(1 + s);
    byte first = sector * 4;
    if (!reselectCard() || !authBlock(first, MFRC522::PICC_CMD_MF_AUTH_KEY_A, KEY_NDEF)) {
      Serial.print("Tekshirish: sektor ");
      Serial.print(sector);
      Serial.println(" kaliti mos emas.");
      return false;
    }
    for (byte b = 0; b < 3; b++) {
      if (!readBlock(first + b, rb) || memcmp(rb, stream + s * 48 + b * 16, 16) != 0) {
        Serial.print("Tekshirish xatosi, blok ");
        Serial.println(first + b);
        return false;
      }
    }
    rfid.PCD_StopCrypto1();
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
  MFRC522::PICC_Type type = rfid.PICC_GetType(rfid.uid.sak);
  Serial.print("Karta turi: ");
  Serial.println(rfid.PICC_GetTypeName(type));

  bool ok = false;
  if (type == MFRC522::PICC_TYPE_MIFARE_UL) {
    Serial.println("NTAG / Ultralight aniqlandi.");
    ok = writeUltralight();
  } else if (type == MFRC522::PICC_TYPE_MIFARE_1K) {
    Serial.println("MIFARE Classic 1K aniqlandi.");
    ok = writeMifareClassic();
  } else {
    Serial.println("Bu karta mos emas. NTAG yoki MIFARE Classic 1K kerak.");
  }

  if (ok) {
    Serial.print("Yozildi: ");
    Serial.println(URL);
    Serial.println("Endi telefonni brelokga tekkizing.");
    done = true;
  } else if (type == MFRC522::PICC_TYPE_MIFARE_UL || type == MFRC522::PICC_TYPE_MIFARE_1K) {
    Serial.println("Yozilmadi. Brelokni oling va qayta tekkizing.");
  }

  rfid.PICC_HaltA();
  rfid.PCD_StopCrypto1();
  delay(1000);
}
