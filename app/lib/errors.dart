import "package:supabase_flutter/supabase_flutter.dart";

String authErrorText(String msg) {
  final m = msg.toLowerCase();
  if (m.contains("invalid login credentials")) {
    return "Email yoki parol noto'g'ri.";
  }
  if (m.contains("email not confirmed")) {
    return "Email hali tasdiqlanmagan. Pochtangizdagi havolani bosing.";
  }
  if (m.contains("already registered") || m.contains("already been registered")) {
    return "Bu email allaqachon ro'yxatdan o'tgan.";
  }
  if (m.contains("password should be at least")) {
    return "Parol kamida 6 belgidan iborat bo'lishi kerak.";
  }
  if (m.contains("unable to validate email") || m.contains("invalid email")) {
    return "Email manzili noto'g'ri.";
  }
  if (m.contains("rate limit") || m.contains("too many")) {
    return "Juda ko'p urinish. Biroz kutib, qayta urinib ko'ring.";
  }
  if (m.contains("signups not allowed") || m.contains("signup is disabled")) {
    return "Ro'yxatdan o'tish vaqtincha o'chirilgan.";
  }
  if (m.contains("failed host lookup") || m.contains("socketexception")) {
    return "Internetga ulanib bo'lmadi. Aloqani tekshiring.";
  }
  return "Xato: $msg";
}

String errorText(Object e) {
  if (e is AuthException) return authErrorText(e.message);
  if (e is PostgrestException) {
    if (e.code == "23505") {
      return "Bu qiymat allaqachon mavjud (ID yoki NFC karta takrorlangan).";
    }
    if (e.code == "42501") {
      return "Bu amal uchun ruxsat yo'q.";
    }
    return "Bazada xato: ${e.message}";
  }
  final low = e.toString().toLowerCase();
  if (low.contains("socketexception") ||
      low.contains("failed host lookup") ||
      low.contains("clientexception")) {
    return "Internetga ulanib bo'lmadi. Aloqani tekshiring.";
  }
  return "Xato: $e";
}
