import "package:flutter/material.dart";
import "package:supabase_flutter/supabase_flutter.dart";

import "../errors.dart";
import "../theme.dart";
import "../widgets/error_retry.dart";

const _dayNames = [
  "",
  "Dushanba",
  "Seshanba",
  "Chorshanba",
  "Payshanba",
  "Juma",
  "Shanba",
  "Yakshanba",
];

String _hm(dynamic t) {
  final s = (t ?? "").toString();
  return s.length >= 5 ? s.substring(0, 5) : s;
}

class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({
    super.key,
    required this.centerId,
    required this.role,
  });

  final String centerId;
  final String role;

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;

  bool get _canEdit => widget.role == "owner" || widget.role == "admin";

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
          .from("schedule")
          .select("id, day_of_week, start_time, end_time, room, group_id, groups(name)")
          .eq("center_id", widget.centerId)
          .order("day_of_week")
          .order("start_time");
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

  Future<void> _openForm({Map<String, dynamic>? row}) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _ScheduleFormDialog(
        centerId: widget.centerId,
        row: row,
      ),
    );
    if (saved == true) _load();
  }

  Future<void> _delete(Map<String, dynamic> row) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Jadval yozuvini o'chirish"),
        content: const Text("Bu dars jadvaldan o'chiriladi. Davom etamizmi?"),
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
      await Supabase.instance.client.from("schedule").delete().eq("id", row["id"]);
      if (mounted) _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  String _groupName(Map<String, dynamic> row) {
    final g = row["groups"];
    if (g is Map) return g["name"]?.toString() ?? "";
    return "";
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text("Dars jadvali")),
      floatingActionButton: _canEdit
          ? FloatingActionButton.extended(
              onPressed: () => _openForm(),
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
                              EmptyNote(text: "Hozircha jadval bo'sh."),
                            ],
                          )
                        : ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                            children: [
                              for (var day = 1; day <= 7; day++)
                                ..._buildDay(theme, day),
                            ],
                          ),
                  ),
      ),
    );
  }

  List<Widget> _buildDay(ThemeData theme, int day) {
    final list = _rows.where((r) => (r["day_of_week"] as num?)?.toInt() == day).toList();
    if (list.isEmpty) return const [];
    return [
      Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 6),
        child: Text(
          _dayNames[day],
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      ...list.map(
        (r) => Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: Colors.indigo.shade50,
              child: Icon(Icons.schedule, color: Colors.indigo.shade700),
            ),
            title: Text(_groupName(r)),
            subtitle: Text(
              "${_hm(r["start_time"])} – ${_hm(r["end_time"])}"
              "${(r["room"]?.toString() ?? "").isEmpty ? "" : " · Xona: ${r["room"]}"}",
            ),
            trailing: _canEdit
                ? PopupMenuButton<String>(
                    onSelected: (v) {
                      if (v == "edit") _openForm(row: r);
                      if (v == "delete") _delete(r);
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: "edit", child: Text("Tahrirlash")),
                      PopupMenuItem(value: "delete", child: Text("O'chirish")),
                    ],
                  )
                : null,
          ),
        ),
      ),
    ];
  }
}

class _ScheduleFormDialog extends StatefulWidget {
  const _ScheduleFormDialog({required this.centerId, this.row});

  final String centerId;
  final Map<String, dynamic>? row;

  @override
  State<_ScheduleFormDialog> createState() => _ScheduleFormDialogState();
}

class _ScheduleFormDialogState extends State<_ScheduleFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _room = TextEditingController();
  List<Map<String, dynamic>> _groups = [];
  bool _groupsLoading = true;
  String? _groupId;
  int _day = 1;
  TimeOfDay _start = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _end = const TimeOfDay(hour: 10, minute: 30);
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _room.text = widget.row?["room"]?.toString() ?? "";
    final r = widget.row;
    if (r != null) {
      _groupId = r["group_id"]?.toString();
      _day = (r["day_of_week"] as num?)?.toInt() ?? 1;
      _start = _parseTime(r["start_time"]) ?? _start;
      _end = _parseTime(r["end_time"]) ?? _end;
    }
    _loadGroups();
  }

  TimeOfDay? _parseTime(dynamic t) {
    final parts = _hm(t).split(":");
    if (parts.length != 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    return TimeOfDay(hour: h, minute: m);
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
    _room.dispose();
    super.dispose();
  }

  String _fmt(TimeOfDay t) =>
      "${t.hour.toString().padLeft(2, "0")}:${t.minute.toString().padLeft(2, "0")}:00";

  Future<void> _pickTime({required bool isStart}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _start : _end,
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _start = picked;
      } else {
        _end = picked;
      }
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    if (_groupId == null) {
      setState(() => _error = "Guruhni tanlang.");
      return;
    }
    final startMin = _start.hour * 60 + _start.minute;
    final endMin = _end.hour * 60 + _end.minute;
    if (endMin <= startMin) {
      setState(() => _error = "Tugash vaqti boshlanishdan keyin bo'lishi kerak.");
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final c = Supabase.instance.client;
      final payload = <String, dynamic>{
        "group_id": _groupId,
        "day_of_week": _day,
        "start_time": _fmt(_start),
        "end_time": _fmt(_end),
        "room": _room.text.trim().isEmpty ? null : _room.text.trim(),
      };
      if (widget.row == null) {
        payload["center_id"] = widget.centerId;
        await c.from("schedule").insert(payload);
      } else {
        await c.from("schedule").update(payload).eq("id", widget.row!["id"]);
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
      title: Text(widget.row == null ? "Yangi dars" : "Darsni tahrirlash"),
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
                    value: _groups.any((g) => g["id"].toString() == _groupId) ? _groupId : null,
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
                DropdownButtonFormField<int>(
                  value: _day,
                  decoration: const InputDecoration(labelText: "Hafta kuni"),
                  items: [
                    for (var i = 1; i <= 7; i++)
                      DropdownMenuItem(value: i, child: Text(_dayNames[i])),
                  ],
                  onChanged: (v) => setState(() => _day = v ?? 1),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickTime(isStart: true),
                        icon: const Icon(Icons.schedule),
                        label: Text("Boshlanish: ${_hm(_fmt(_start))}"),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickTime(isStart: false),
                        icon: const Icon(Icons.schedule),
                        label: Text("Tugash: ${_hm(_fmt(_end))}"),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _room,
                  decoration: const InputDecoration(
                    labelText: "Xona (ixtiyoriy)",
                    prefixIcon: Icon(Icons.meeting_room_outlined),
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
