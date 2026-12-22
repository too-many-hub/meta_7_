import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:supabase_flutter/supabase_flutter.dart";

import "../errors.dart";
import "../format.dart";
import "../theme.dart";
import "../widgets/error_retry.dart";

class LessonsScreen extends StatefulWidget {
  const LessonsScreen({
    super.key,
    required this.centerId,
    required this.role,
  });

  final String centerId;
  final String role;

  @override
  State<LessonsScreen> createState() => _LessonsScreenState();
}

class _LessonsScreenState extends State<LessonsScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;

  bool get _canAdd =>
      widget.role == "owner" || widget.role == "admin" || widget.role == "teacher";

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await Supabase.instance.client
          .from("online_lessons")
          .select("id, title, link, starts_at, created_at, groups(name)")
          .eq("center_id", widget.centerId)
          .order("created_at", ascending: false)
          .limit(200);
      if (!mounted) return;
      setState(() {
        _rows = List<Map<String, dynamic>>.from(data);
        _loading = false;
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
      builder: (_) => _LessonFormDialog(centerId: widget.centerId),
    );
    if (saved == true) _load();
  }

  Future<void> _delete(Map<String, dynamic> row) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Darsni o'chirish"),
        content: Text("\"${row["title"]}\" darsini o'chirasizmi?"),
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
    try {
      await Supabase.instance.client.from("online_lessons").delete().eq("id", row["id"]);
      if (mounted) _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  Future<void> _copy(String link) async {
    await Clipboard.setData(ClipboardData(text: link));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Havola nusxalandi.")),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text("Onlayn darslar")),
      floatingActionButton: _canAdd
          ? FloatingActionButton.extended(
              onPressed: _openForm,
              icon: const Icon(Icons.add),
              label: const Text("Dars qo'shish"),
            )
          : null,
      body: SeasonBackground(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? ErrorRetry(message: _error!, onRetry: _load)
                : RefreshIndicator(
                    onRefresh: _load,
                    child: _rows.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(24),
                            children: const [
                              EmptyNote(text: "Hozircha onlayn dars yo'q."),
                            ],
                          )
                        : ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                            children: _rows.map((r) => _card(theme, r)).toList(),
                          ),
                  ),
      ),
    );
  }

  Widget _card(ThemeData theme, Map<String, dynamic> r) {
    final group = r["groups"];
    final groupName = group is Map ? (group["name"]?.toString() ?? "") : "";
    final link = r["link"]?.toString() ?? "";
    final startsAt = r["starts_at"];
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: Colors.blue.shade50,
              child: Icon(Icons.videocam_outlined, color: Colors.blue.shade700),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r["title"]?.toString() ?? "",
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (groupName.isNotEmpty) groupName,
                      if (startsAt != null) fmtTime(startsAt),
                    ].join(" · "),
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 6),
                  SelectableText(
                    link,
                    style: TextStyle(color: theme.colorScheme.primary),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: "Havolani nusxalash",
              icon: const Icon(Icons.copy_outlined),
              onPressed: () => _copy(link),
            ),
            if (_canAdd)
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == "delete") _delete(r);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: "delete", child: Text("O'chirish")),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _LessonFormDialog extends StatefulWidget {
  const _LessonFormDialog({required this.centerId});

  final String centerId;

  @override
  State<_LessonFormDialog> createState() => _LessonFormDialogState();
}

class _LessonFormDialogState extends State<_LessonFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _link = TextEditingController();
  List<Map<String, dynamic>> _groups = [];
  bool _groupsLoading = true;
  String? _groupId;
  DateTime? _startsAt;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadGroups();
  }

  Future<void> _loadGroups() async {
    try {
      final data = await Supabase.instance.client
          .from("groups")
          .select("id, name")
          .eq("center_id", widget.centerId)
          .order("name");
      if (!mounted) return;
      setState(() {
        _groups = List<Map<String, dynamic>>.from(data);
        _groupsLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = errorText(e);
        _groupsLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _link.dispose();
    super.dispose();
  }

  Future<void> _pickStartsAt() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _startsAt ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_startsAt ?? now),
    );
    if (time == null) return;
    setState(() {
      _startsAt = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    if (_groupId == null) {
      setState(() => _error = "Guruhni tanlang.");
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final c = Supabase.instance.client;
      await c.from("online_lessons").insert({
        "center_id": widget.centerId,
        "group_id": _groupId,
        "title": _title.text.trim(),
        "link": _link.text.trim(),
        "starts_at": _startsAt?.toUtc().toIso8601String(),
        "created_by": c.auth.currentUser?.id,
      });
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = errorText(e);
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text("Onlayn dars qo'shish"),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_groupsLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: LinearProgressIndicator(),
                  )
                else
                  DropdownButtonFormField<String>(
                    value: _groupId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: "Guruh"),
                    items: _groups
                        .map(
                          (g) => DropdownMenuItem(
                            value: g["id"].toString(),
                            child: Text(g["name"]?.toString() ?? ""),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _groupId = v),
                  ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(
                    labelText: "Dars nomi",
                    hintText: "Masalan: Ingliz tili — 12-mavzu",
                  ),
                  validator: (v) =>
                      (v == null || v.trim().length < 2) ? "Nomini kiriting" : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _link,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: "Havola",
                    hintText: "https://meet.google.com/...",
                  ),
                  validator: (v) {
                    final s = (v ?? "").trim();
                    if (s.isEmpty) return "Havolani kiriting";
                    if (!s.startsWith("http://") && !s.startsWith("https://")) {
                      return "Havola http:// yoki https:// bilan boshlansin";
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _pickStartsAt,
                  icon: const Icon(Icons.event_outlined),
                  label: Text(
                    _startsAt == null
                        ? "Boshlanish vaqti (ixtiyoriy)"
                        : "Boshlanish: ${fmtTime(_startsAt)}",
                  ),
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
