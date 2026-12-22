import "dart:convert";

import "package:flutter/material.dart";
import "package:supabase_flutter/supabase_flutter.dart";

import "../errors.dart";
import "../widgets/error_retry.dart";

/// Xodimlar (direktor va o'qituvchilar).
///
/// Ega (owner) direktor va o'qituvchi qo'shadi, direktor (admin) esa
/// o'qituvchi qo'shadi. Hisobni Supabase Edge Function `admin-users` yaratadi
/// (service_role kaliti faqat serverda qoladi, ilovaga qo'yilmaydi).
class StaffScreen extends StatefulWidget {
  const StaffScreen({
    super.key,
    required this.centerId,
    required this.role,
    required this.profileId,
  });

  final String centerId;
  final String role;
  final String profileId;

  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  List<Map<String, dynamic>> _staff = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final rows = await Supabase.instance.client
          .from("profiles")
          .select("id, full_name, phone, role, is_active, created_at")
          .eq("center_id", widget.centerId)
          .inFilter("role", ["admin", "teacher"])
          .order("created_at");
      if (!mounted) return;
      setState(() {
        _staff = List<Map<String, dynamic>>.from(rows);
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = errorText(e);
        _loading = false;
      });
    }
  }

  Future<void> _openForm() async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _StaffFormDialog(
        centerId: widget.centerId,
        callerRole: widget.role,
      ),
    );
    if (saved == true) _load(silent: true);
  }

  Future<void> _resetPassword(Map<String, dynamic> person) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("Yangi parol: ${person["full_name"]}"),
        content: SizedBox(
          width: 380,
          child: TextField(
            controller: ctrl,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: "Yangi parol",
              hintText: "Kamida 6 belgi",
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Bekor qilish"),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Saqlash"),
          ),
        ],
      ),
    );
    final pwd = ctrl.text.trim();
    ctrl.dispose();
    if (ok != true) return;
    if (pwd.length < 6) {
      _snack("Parol kamida 6 belgidan iborat bo'lishi kerak.");
      return;
    }
    final res = await _call({
      "action": "reset_password",
      "user_id": person["id"],
      "password": pwd,
    });
    if (res.ok) {
      _snack("Parol yangilandi. Yangi parolni xodimga bering.");
    } else {
      _snack(res.error);
    }
  }

  Future<void> _delete(Map<String, dynamic> person) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Xodimni o'chirish"),
        content: Text(
          "\"${person["full_name"]}\" hisobini o'chirasizmi?\n"
          "Uning guruhlari o'qituvchisiz qoladi, hisobga kirish yopiladi.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Bekor qilish"),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("O'chirish"),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final res = await _call({"action": "delete", "user_id": person["id"]});
    if (res.ok) {
      _snack("Xodim o'chirildi.");
      _load(silent: true);
    } else {
      _snack(res.error);
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(text)));
  }

  Future<({bool ok, String error})> _call(Map<String, dynamic> body) async {
    try {
      final res = await Supabase.instance.client.functions
          .invoke("admin-users", body: body);
      final data = res.data;
      Map<String, dynamic> map = {};
      if (data is Map) {
        map = Map<String, dynamic>.from(data);
      } else if (data is String && data.trim().isNotEmpty) {
        try {
          final d = jsonDecode(data);
          if (d is Map) map = Map<String, dynamic>.from(d);
        } catch (_) {}
      }
      if (map["ok"] == true) return (ok: true, error: "");
      return (
        ok: false,
        error: map["error"]?.toString() ?? "Amal bajarilmadi. Qayta urinib ko'ring.",
      );
    } on FunctionException catch (e) {
      if (e.status == 404) {
        return (
          ok: false,
          error:
              "Xodimlar funksiyasi hali o'rnatilmagan. Supabase -> Edge Functions -> "
              "admin-users funksiyasini joylashtiring (README 6.5).",
        );
      }
      return (ok: false, error: "Server xatosi (${e.status}). Qayta urinib ko'ring.");
    } catch (e) {
      final low = e.toString().toLowerCase();
      if (low.contains("failed host lookup") ||
          low.contains("socketexception") ||
          low.contains("clientexception")) {
        return (ok: false, error: "Internetga ulanib bo'lmadi. Aloqani tekshiring.");
      }
      return (ok: false, error: errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _staff.isEmpty) {
      return ErrorRetry(message: _error!, onRetry: () => _load());
    }
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openForm,
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: const Text("Xodim qo'shish"),
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(silent: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            Text(
              "Xodimlar",
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              "Jami: ${_staff.length} ta. Direktor va o'qituvchilar shu yerdan qo'shiladi.",
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (_staff.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  "Hozircha xodim yo'q. \"Xodim qo'shish\" tugmasini bosing: "
                  "email va parol berasiz, xodim shu parol bilan ilovaga kiradi.",
                  textAlign: TextAlign.center,
                ),
              ),
            ..._staff.map(
              (p) => _StaffCard(
                person: p,
                isSelf: p["id"]?.toString() == widget.profileId,
                onResetPassword: () => _resetPassword(p),
                onDelete: () => _delete(p),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StaffCard extends StatelessWidget {
  const _StaffCard({
    required this.person,
    required this.isSelf,
    required this.onResetPassword,
    required this.onDelete,
  });

  final Map<String, dynamic> person;
  final bool isSelf;
  final VoidCallback onResetPassword;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final role = person["role"]?.toString() ?? "";
    final isAdmin = role == "admin";
    final name = person["full_name"]?.toString() ?? "";
    final phone = person["phone"]?.toString() ?? "";
    final active = person["is_active"] != false;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
        leading: CircleAvatar(
          backgroundColor: isAdmin
              ? theme.colorScheme.primary.withValues(alpha: 0.14)
              : theme.colorScheme.tertiary.withValues(alpha: 0.14),
          child: Icon(
            isAdmin ? Icons.admin_panel_settings_outlined : Icons.school_outlined,
            color: isAdmin ? theme.colorScheme.primary : theme.colorScheme.tertiary,
          ),
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                name.isEmpty ? "(ism kiritilmagan)" : name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: (isAdmin ? theme.colorScheme.primary : theme.colorScheme.tertiary)
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                isAdmin ? "Direktor" : "O'qituvchi",
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        subtitle: Text(
          [
            if (phone.isNotEmpty) phone,
            if (!active) "vaqtincha o'chirilgan",
            if (isSelf) "bu siz",
          ].join("  ·  "),
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (v) {
            if (v == "pwd") onResetPassword();
            if (v == "del") onDelete();
          },
          itemBuilder: (_) => [
            const PopupMenuItem(
              value: "pwd",
              child: Row(
                children: [
                  Icon(Icons.key_outlined),
                  SizedBox(width: 8),
                  Text("Parolni yangilash"),
                ],
              ),
            ),
            PopupMenuItem(
              value: "del",
              enabled: !isSelf,
              child: const Row(
                children: [
                  Icon(Icons.person_remove_outlined),
                  SizedBox(width: 8),
                  Text("O'chirish"),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StaffFormDialog extends StatefulWidget {
  const _StaffFormDialog({required this.centerId, required this.callerRole});

  final String centerId;
  final String callerRole;

  @override
  State<_StaffFormDialog> createState() => _StaffFormDialogState();
}

class _StaffFormDialogState extends State<_StaffFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  late String _role;
  bool _showPassword = false;
  bool _saving = false;
  String? _error;

  bool get _canCreateAdmin => widget.callerRole == "owner";

  @override
  void initState() {
    super.initState();
    _role = "teacher";
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final res = await Supabase.instance.client.functions.invoke(
        "admin-users",
        body: {
          "action": "create",
          "center_id": widget.centerId,
          "full_name": _name.text.trim(),
          "email": _email.text.trim(),
          "phone": _phone.text.trim().isEmpty ? null : _phone.text.trim(),
          "password": _password.text,
          "role": _role,
        },
      );
      final data = res.data;
      Map<String, dynamic> map = {};
      if (data is Map) {
        map = Map<String, dynamic>.from(data);
      } else if (data is String && data.trim().isNotEmpty) {
        try {
          final d = jsonDecode(data);
          if (d is Map) map = Map<String, dynamic>.from(d);
        } catch (_) {}
      }
      if (!mounted) return;
      if (map["ok"] == true) {
        Navigator.of(context).pop(true);
        return;
      }
      setState(() {
        _error = map["error"]?.toString() ?? "Xodim qo'shilmadi.";
        _saving = false;
      });
    } on FunctionException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.status == 404
            ? "Xodimlar funksiyasi (admin-users) hali o'rnatilmagan. README 6.5 ga qarang."
            : "Server xatosi (${e.status}). Qayta urinib ko'ring.";
        _saving = false;
      });
    } catch (e) {
      if (!mounted) return;
      final low = e.toString().toLowerCase();
      setState(() {
        _error = (low.contains("failed host lookup") ||
                low.contains("socketexception") ||
                low.contains("clientexception"))
            ? "Internetga ulanib bo'lmadi. Aloqani tekshiring."
            : "Xato: $e";
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text("Yangi xodim"),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _name,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: "F.I.Sh",
                    hintText: "Masalan: Ali Valiyev",
                  ),
                  validator: (v) => (v == null || v.trim().length < 2)
                      ? "Xodim ismini kiriting"
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: "Email (kirish uchun)",
                    hintText: "ali@example.com",
                  ),
                  validator: (v) {
                    final s = (v ?? "").trim();
                    if (s.isEmpty) return "Email kiriting";
                    if (!RegExp(r"^[^@\s]+@[^@\s]+\.[^@\s]+$").hasMatch(s)) {
                      return "Email noto'g'ri";
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: "Telefon (ixtiyoriy)",
                    hintText: "+998 90 123 45 67",
                  ),
                ),
                const SizedBox(height: 12),
                if (_canCreateAdmin)
                  DropdownButtonFormField<String>(
                    initialValue: _role,
                    decoration: const InputDecoration(labelText: "Lavozim"),
                    items: const [
                      DropdownMenuItem(value: "teacher", child: Text("O'qituvchi")),
                      DropdownMenuItem(value: "admin", child: Text("Direktor (admin)")),
                    ],
                    onChanged: (v) => setState(() => _role = v ?? "teacher"),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      "Lavozim: O'qituvchi\nDirektor faqat o'qituvchi qo'sha oladi.",
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password,
                  obscureText: !_showPassword,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    labelText: "Boshlang'ich parol",
                    hintText: "Kamida 6 belgi",
                    suffixIcon: IconButton(
                      tooltip: _showPassword ? "Parolni yashirish" : "Parolni ko'rsatish",
                      icon: Icon(
                        _showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                      ),
                      onPressed: () => setState(() => _showPassword = !_showPassword),
                    ),
                  ),
                  validator: (v) => (v == null || v.length < 6)
                      ? "Parol kamida 6 belgidan iborat bo'lsin"
                      : null,
                ),
                const SizedBox(height: 8),
                Text(
                  "Xodim shu email va parol bilan ilovaga kiradi. Emailni tasdiqlash shart emas, "
                  "chunki hisobni siz yaratdingiz.",
                  style: theme.textTheme.bodySmall,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text("Bekor qilish"),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text("Saqlash"),
        ),
      ],
    );
  }
}
