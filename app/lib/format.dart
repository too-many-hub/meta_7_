String fmtTime(dynamic ts) {
  if (ts == null) return "";
  final dt = DateTime.tryParse(ts.toString())?.toLocal();
  if (dt == null) return "";
  String two(int n) => n.toString().padLeft(2, "0");
  return "${two(dt.day)}.${two(dt.month)}.${dt.year} ${two(dt.hour)}:${two(dt.minute)}";
}

String roleLabel(String role) {
  switch (role) {
    case "owner":
      return "Ega";
    case "admin":
      return "Direktor";
    case "teacher":
      return "O'qituvchi";
    case "student":
      return "O'quvchi";
    default:
      return "Foydalanuvchi";
  }
}
