import "package:flutter/material.dart";
import "package:supabase_flutter/supabase_flutter.dart";

import "../errors.dart";
import "../widgets/error_retry.dart";

class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key, required this.centerId});

  final String centerId;

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _TeacherOption {
  const _TeacherOption(this.id, this.name);

  final String id;
  final String name;
}

class _GroupsScreenState extends State<GroupsScreen> {
  List<Map<String, dynamic>> _groups = [];
  List<_TeacherOption> _teachers = [];
  bool _loading = true;
  String? _error;
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _load();
    _subscribe();
  }

  void _subscribe() {
    final c = Supabase.instance.client;
    final channel = c.channel("center-${widget.centerId}-groups");
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: "public",
      table: "groups",
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: "center_id",
        value: widget.centerId,
      ),
      callback: (_) {
        if (mounted) _load(silent: true);
      },
    );
    channel.subscribe();
    _channel = channel;
  }

  @override
  void dispose() {
    final channel = _channel;
    if (channel != null) {
      Supabase.instance.client.removeChannel(channel);
    }
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final c = Supabase.instance.client;
      final groups = await c
          .from("groups")
          .select(
              "id, name, room, teacher_id, profiles(full_name), group_students(count)")
          .eq("center_id", widget.centerId)
          .order("name");
      final teachers = await c
          .from("profiles")
          .select("id, full_name")
          .eq("role", "teacher")
          .eq("center_id", widget.centerId)
          .order("full_name");
      if (!mounted) return;
      setState(() {
        _groups = List<Map<String, dynamic>>.from(groups);
        _teachers = teachers
            .map((t) =>
                _TeacherOption(t["id"].toString(), t["full_name"].toString()))
            .toList();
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

  String _teacherName(Map<String, dynamic> g) {
    final t = g["profiles"];
    if (t is Map) return t["full_name"]?.toString() ?? "";
    return "";
  }

  int _studentCount(Map<String, dynamic> g) {
    final gs = g["group_students"];
    if (gs is List && gs.isNotEmpty && gs.first is Map) {
      return int.tryParse(gs.first["count"].toString()) ?? 0;
    }
    return 0;
  }

  Future<void> _openForm({Map<String, dynamic>? group}) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _GroupFormDialog(
        centerId: widget.centerId,
        group: group,
        teachers: _teachers,
      ),
    );
    if (saved == true) _load(silent: true);
  }

  Future<void> _delete(Map<String, dynamic> g) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Guruhni o'chirish"),
        content: Text(
          "\"${g["name"]}\" guruhini o'chirasizmi?\n"
          "O'quvchilar guruhsiz qoladi, jadval va dars yozuvlari ham o'chadi.",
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
    try {
      await Supabase.instance.client.from("groups").delete().eq("id", g["id"]);
      if (mounted) _load(silent: true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _groups.isEmpty) {
      return ErrorRetry(message: _error!, onRetry: () => _load());
    }
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.group_add_outlined),
        label: const Text("Guruh qo'shish"),
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(silent: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            Text(
              "Guruhlar",
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              "Jami: ${_groups.length} ta guruh.",
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (_groups.isEmpty)
              const EmptyNote(
                text: "Hozircha guruh yo'q. Qo'shish uchun tugmani bosing.",
              ),
            ..._groups.map(
              (g) => _GroupCard(
                group: g,
                teacherName: _teacherName(g),
                studentCount: _studentCount(g),
                onEdit: () => _openForm(group: g),
                onDelete: () => _delete(g),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({
    required this.group,
    required this.teacherName,
    required this.studentCount,
    required this.onEdit,
    required this.onDelete,
  });

  final Map<String, dynamic> group;
  final String teacherName;
  final int studentCount;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final room = (group["room"] ?? "").toString();
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
        leading: CircleAvatar(
          backgroundColor: Colors.indigo.shade50,
          child: Icon(Icons.groups_outlined, color: Colors.indigo.shade700),
        ),
        title: Text(
          group["name"]?.toString() ?? "",
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            Text("O'quvchilar: $studentCount ta${room.isEmpty ? "" : "  ·  Xona: $room"}"),
            Text(
              teacherName.isEmpty
                  ? "O'qituvchi: biriktirilmagan"
                  : "O'qituvchi: $teacherName",
            ),
          ],
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (v) {
            if (v == "edit") onEdit();
            if (v == "delete") onDelete();
          },
          itemBuilder: (_) => const [
            PopupMenuItem(
              value: "edit",
              child: Row(
                children: [
                  Icon(Icons.edit_outlined),
                  SizedBox(width: 8),
                  Text("Tahrirlash"),
                ],
              ),
            ),
            PopupMenuItem(
              value: "delete",
              child: Row(
                children: [
                  Icon(Icons.delete_outline),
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

class _GroupFormDialog extends StatefulWidget {
  const _GroupFormDialog({
    required this.centerId,
    required this.teachers,
    this.group,
  });

  final String centerId;
  final List<_TeacherOption> teachers;
  final Map<String, dynamic>? group;

  @override
  State<_GroupFormDialog> createState() => _GroupFormDialogState();
}

class _GroupFormDialogState extends State<_GroupFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _room;
  late String _teacherId;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final g = widget.group;
    _name = TextEditingController(text: g?["name"]?.toString() ?? "");
    _room = TextEditingController(text: g?["room"]?.toString() ?? "");
    final tid = g?["teacher_id"]?.toString() ?? "";
    _teacherId = widget.teachers.any((t) => t.id == tid) ? tid : "";
  }

  @override
  void dispose() {
    _name.dispose();
    _room.dispose();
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
      final c = Supabase.instance.client;
      final payload = <String, dynamic>{
        "center_id": widget.centerId,
        "name": _name.text.trim(),
        "room": _room.text.trim().isEmpty ? null : _room.text.trim(),
        "teacher_id": _teacherId.isEmpty ? null : _teacherId,
      };
      final existing = widget.group;
      if (existing == null) {
        await c.from("groups").insert(payload);
      } else {
        payload.remove("center_id");
        await c.from("groups").update(payload).eq("id", existing["id"]);
      }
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
      title: Text(widget.group == null ? "Yangi guruh" : "Guruhni tahrirlash"),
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
                  decoration:
                      const InputDecoration(labelText: "Guruh nomi", hintText: "Masalan: Matematika-1"),
                  validator: (v) => (v == null || v.trim().length < 2)
                      ? "Guruh nomini kiriting"
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _room,
                  decoration: const InputDecoration(
                    labelText: "Xona (ixtiyoriy)",
                    hintText: "Masalan: 101",
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _teacherId,
                  decoration:
                      const InputDecoration(labelText: "O'qituvchi (ixtiyoriy)"),
                  items: [
                    const DropdownMenuItem(
                      value: "",
                      child: Text("— Biriktirilmagan —"),
                    ),
                    ...widget.teachers.map(
                      (t) => DropdownMenuItem(value: t.id, child: Text(t.name)),
                    ),
                  ],
                  onChanged: (v) => setState(() => _teacherId = v ?? ""),
                ),
                const SizedBox(height: 8),
                if (widget.teachers.isEmpty)
                  Text(
                    "O'qituvchi ro'yxati bo'sh. Avval foydalanuvchini \"teacher\" rolida belgilang.",
                    style: theme.textTheme.bodySmall,
                  ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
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
