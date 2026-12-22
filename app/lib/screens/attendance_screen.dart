import "package:flutter/material.dart";
import "package:supabase_flutter/supabase_flutter.dart";

import "../errors.dart";
import "../format.dart";
import "../theme.dart";
import "../widgets/attendance_tile.dart";
import "../widgets/error_retry.dart";

/// Davomat yozuvlari ro'yxati. Owner, admin va o'qituvchi xato yozuvni bekor qila oladi.
class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({
    super.key,
    required this.centerId,
    required this.role,
  });

  final String centerId;
  final String role;

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;

  bool get _canVoid => widget.role != "student";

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
      final data = await Supabase.instance.client
          .from("attendance")
          .select("id, kind, scanned_at, voided_at, void_reason, students(full_name)")
          .eq("center_id", widget.centerId)
          .order("scanned_at", ascending: false)
          .limit(200);
      if (!mounted) return;
      setState(() {
        _rows = List<Map<String, dynamic>>.from(data);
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

  Future<void> _void(Map<String, dynamic> row) async {
    final student = row["students"];
    final name = student is Map ? (student["full_name"]?.toString() ?? "") : "";
    final kindLabel = row["kind"] == "in" ? "kirish" : "chiqish";
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _VoidDialog(
        title: "$name — $kindLabel (${fmtTime(row["scanned_at"])})",
      ),
    );
    if (reason == null || !mounted) return;
    try {
      final res = await Supabase.instance.client.rpc(
        "void_attendance",
        params: {
          "p_attendance_id": row["id"],
          "p_reason": reason,
        },
      );
      final map = res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
      if (map["status"] != "ok") {
        _snack(_voidError(map["message"]?.toString()));
        return;
      }
      _snack("Yozuv bekor qilindi. Ota-onaga tuzatish xabari yuboriladi.");
      _load(silent: true);
    } catch (e) {
      _snack(errorText(e));
    }
  }

  Future<void> _confirmVoid(Map<String, dynamic> row) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Yozuvni bekor qilasizmi?"),
        content: const Text(
          "Yozuv tarixda qoladi, lekin bekor qilingan deb belgilanadi. "
          "Ota-onaga tuzatish xabari yuboriladi.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text("Yo'q"),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text("Ha, bekor qilish"),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _void(row);
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String _voidError(String? code) {
    switch (code) {
      case "reason_required":
        return "Sababni yozing (kamida 3 belgi).";
      case "already_voided":
        return "Bu yozuv avval bekor qilingan.";
      case "not_allowed":
        return "Siz bu yozuvni bekor qila olmaysiz.";
      case "not_found":
        return "Yozuv topilmadi.";
      case "not_authenticated":
        return "Qayta kirib ko'ring.";
      default:
        return "Bekor qilib bo'lmadi. Qayta urinib ko'ring.";
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text("Davomat")),
      body: SeasonBackground(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? ErrorRetry(message: _error!, onRetry: _load)
                : RefreshIndicator(
                    onRefresh: () => _load(silent: true),
                    child: _rows.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(24),
                            children: const [EmptyNote(text: "Hozircha yozuv yo'q.")],
                          )
                        : ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(16),
                            children: [
                              if (_canVoid)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Text(
                                    "Xato yozuvni bekor qilish uchun yozuv yonidagi ⛔ tugmasini bosing.",
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ),
                              ..._rows.map(
                                (row) => AttendanceTile.fromRow(
                                  row,
                                  onVoid: _canVoid ? () => _confirmVoid(row) : null,
                                ),
                              ),
                            ],
                          ),
                  ),
      ),
    );
  }
}

class _VoidDialog extends StatefulWidget {
  const _VoidDialog({required this.title});

  final String title;

  @override
  State<_VoidDialog> createState() => _VoidDialogState();
}

class _VoidDialogState extends State<_VoidDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valid = _ctrl.text.trim().length >= 3;
    return AlertDialog(
      title: const Text("Bekor qilish sababi"),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.title),
          const SizedBox(height: 8),
          const Text("Masalan: breloq boshqa o'quvchida edi yoki xato tekkizildi."),
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            autofocus: true,
            maxLength: 200,
            minLines: 2,
            maxLines: 3,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: "Sabab"),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text("Yopish"),
        ),
        FilledButton(
          onPressed: valid ? () => Navigator.of(context).pop(_ctrl.text.trim()) : null,
          child: const Text("Bekor qilish"),
        ),
      ],
    );
  }
}
