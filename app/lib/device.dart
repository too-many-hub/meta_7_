import "dart:math";

import "package:shared_preferences/shared_preferences.dart";
import "package:supabase_flutter/supabase_flutter.dart";

// 1 qurilma = 1 hisob. Qurilma raqami shu qurilmada bir marta yaratilib saqlanadi.
class DeviceId {
  static const String _key = "meta7_device_fp";

  static Future<String> getFingerprint() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_key);
    if (saved != null && saved.isNotEmpty) return saved;

    final rand = Random.secure();
    final bytes = List<int>.generate(16, (_) => rand.nextInt(256));
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, "0")).join();
    final fp = "dev-$hex";
    await prefs.setString(_key, fp);
    return fp;
  }
}

class DeviceBinding {
  static String _messageFor(String code) {
    switch (code) {
      case "device_taken":
        return "Bu qurilma boshqa hisobga bog'langan.";
      case "user_has_other_device":
        return "Bu hisob boshqa qurilmaga bog'langan. Ega yoki direktor qurilmani bo'shatishi kerak.";
      case "not_authenticated":
        return "Avval tizimga kiring.";
      default:
        return "Qurilmani bog'lashda xato ($code).";
    }
  }

  // Muvaffaqiyatli bo'lsa null, aks holda foydalanuvchiga ko'rsatiladigan xabar.
  static Future<String?> bind() async {
    final client = Supabase.instance.client;
    final fp = await DeviceId.getFingerprint();
    final res = await client.rpc("bind_device", params: {"p_fingerprint": fp});
    if (res is Map) {
      final status = res["status"]?.toString();
      if (status == "ok") return null;
      return _messageFor(res["message"]?.toString() ?? "unknown");
    }
    return "Qurilmani bog'lashda kutilmagan javob.";
  }
}
