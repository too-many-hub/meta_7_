import "package:flutter/material.dart";
import "package:supabase_flutter/supabase_flutter.dart";

import "../errors.dart";
import "../format.dart";
import "../widgets/error_retry.dart";

/// Uy vazifalari: o'qituvchi vazifa beradi, o'quvchi javob yuboradi,
/// o'qituvchi javobni ko'rib "tekshirildi" deb belgilaydi va izoh yozadi.
class HomeworkScreen extends StatefulWidget {
  const HomeworkScreen({
    super.key,
    required this.centerId,
    required this.role,
    required this.profileId,
  });

  final String centerId;
  final String role;
  final String profileId;

  @override
  State<HomeworkScreen> createState() => _HomeworkScreenState();
}

class _HomeworkScreenState extends State<HomeworkScreen> {
  List<Map<String, dynamic>> _homework = [];
  List<Map<String, dynamic>> _submissions = [];
  List<Map<String, dynamic>> _groups = [];
  String? _myStudentId;
  bool _loading = true;
  String? _error;
  RealtimeChannel? _channel;

  bool get _isStudent => widget.role == "student";

  @override
  void initState() {
    super.initState();
    _load();
    _subscribe();
  }

  void _subscribe() {
    final c = Supabase.instance.client;
    final channel = c.channel("center-${widget.centerId}-homework");
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: "public",
      table: "homework",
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
    if (channel != null) Supabase.instance.client.removeChannel(channel);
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
      final hw = await c
          .from("homework")
          .select("id, title, description, due_date, created_at, group_id, groups(name)")
          .eq("center_id", widget.centerId)
          .order("created_at", ascending: false);
      final subs = await c
          .from("homework_submissions")
          .select("id, homework_id, student_id, content, link, submitted_at, status, teacher_comment, students(full_name)")
          .order("submitted_at", ascending: false);
      List<Map<String, dynamic>> groups = [];
      if (!_isStudent) {
        final g = await c
            .from("groups")
            .select("id, name")
            .eq("center_id", widget.centerId)
            .order("name");
        groups = List<Map<String, dynamic>>.from(g);
      }
      String? myStudentId;
      if (_isStudent) {
        final me = await c
            .from("students")
            .select("id")
            .eq("profile_id", widget.profileId)
            .maybeSingle();
        myStudentId = me?["id"]?.toString();
      }
      if (!mounted) return;
      setState(() {
        _homework = List<Map<String, dynamic>>.from(hw);
        _submissions = List<Map<String, dynamic>>.from(subs);
        _groups = groups;
        _myStudentId = myStudentId;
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

  String _fmtDate(dynamic d) {
    if (d == null) return "";
    final s = d.toString();
    final parts = s.split("-");
    if (parts.length != 3) return s;
    return "${parts[2]}.${parts[1]}.${parts[0]}";
  }

  Future<void> _createHomework() async {
    if (_groups.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Avval \"Guruhlar\" bo'limida guruh yarating.")),
      );
      return;
    }
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _HomeworkDialog(
        centerId: widget.centerId,
        teacherId: widget.profileId,
        groups: _groups,
      ),
    );
    if (saved == true) _load(silent: true);
  }

  Future<void> _submit(Map<String, dynamic> hw, {Map<String, dynamic>? existing}) async {
    final sid = _myStudentId;
    if (sid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Sizga o'quvchi profili biriktirilmagan. Direktorga murojaat qiling.")),
      );
      return;
    }
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _SubmitDialog(
        homeworkId: hw["id"].toString(),
        studentId: sid,
        existing: existing,
      ),
    );
    if (saved == true) _load(silent: true);
  }

  Future<void> _check(Map<String, dynamic> sub) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _CheckDialog(sub: sub, checkerId: widget.profileId),
    );
    if (changed == true) _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _homework.isEmpty) {
      return ErrorRetry(message: _error!, onRetry: () => _load());
    }
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: _isStudent
          ? null
          : FloatingActionButton.extended(
              onPressed: _createHomework,
              icon: const Icon(Icons.assignment_add),
              label: const Text("Vazifa berish"),
            ),
      body: RefreshIndicator(
        onRefresh: () => _load(silent: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            Text("Uy vazifalari", style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
              _isStudent
                  ? "O'qituvchi bergan vazifalar. Javobni matn yoki havola (rasm/fayl) bilan yuboring."
                  : "Guruhga vazifa bering. O'quvchilar javobini shu yerda ko'rasiz.",
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (_homework.isEmpty)
              const EmptyNote(text: "Hozircha vazifa yo'q.")
            else
              ..._homework.map((hw) {
                final subs = _submissions
                    .where((s) => s["homework_id"].toString() == hw["id"].toString())
                    .toList();
                final g = hw["groups"];
                final groupName = g is Map ? (g["name"]?.toString() ?? "") : "";
                return _HomeworkCard(
                  hw: hw,
                  groupName: groupName,
                  dueText: _fmtDate(hw["due_date"]),
                  submissions: subs,
                  isStudent: _isStudent,
                  myStudentId: _myStudentId,
                  onSubmit: (existing) => _submit(hw, existing: existing),
                  onCheck: _check,
                );
              }),
          ],
        ),
      ),
    );
  }
}

class _HomeworkCard extends StatelessWidget {
  const _HomeworkCard({
    required this.hw,
    required this.groupName,
    required this.dueText,
    required this.submissions,
    required this.isStudent,
    required this.myStudentId,
    required this.onSubmit,
    required this.onCheck,
  });

  final Map<String, dynamic> hw;
  final String groupName;
  final String dueText;
  final List<Map<String, dynamic>> submissions;
  final bool isStudent;
  final String? myStudentId;
  final void Function(Map<String, dynamic>? existing) onSubmit;
  final void Function(Map<String, dynamic> sub) onCheck;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final desc = (hw["description"] ?? "").toString();
    Map<String, dynamic>? mine;
    if (isStudent && myStudentId != null) {
      for (final s in submissions) {
        if (s["student_id"].toString() == myStudentId) {
          mine = s;
          break;
        }
      }
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    (hw["title"] ?? "").toString(),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                ),
                if (groupName.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(groupName, style: const TextStyle(fontSize: 12)),
                  ),
              ],
            ),
            if (desc.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(desc),
            ],
            const SizedBox(height: 6),
            Text(
              "Berilgan: ${fmtTime(hw["created_at"])}${dueText.isEmpty ? "" : "  ·  Muddat: $dueText"}",
              style: theme.textTheme.bodySmall,
            ),
            if (isStudent) ...[
              const Divider(height: 20),
              if (mine == null)
                Row(
                  children: [
                    Expanded(child: Text("Javob yuborilmagan", style: TextStyle(color: Colors.orange.shade800))),
                    FilledButton.icon(
                      onPressed: () => onSubmit(null),
                      icon: const Icon(Icons.upload_outlined, size: 18),
                      label: const Text("Javob yuborish"),
                    ),
                  ],
                )
              else
                _MySubmission(sub: mine, onEdit: () => onSubmit(mine)),
            ] else ...[
              const Divider(height: 20),
              if (submissions.isEmpty)
                Text("Hali javob yo'q.", style: theme.textTheme.bodySmall)
              else ...[
                Text(
                  "Javoblar: ${submissions.length} ta · Tekshirilgan: ${submissions.where((s) => s["status"] == "checked").length} ta",
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 6),
                ...submissions.map((s) => _SubmissionTile(sub: s, onTap: () => onCheck(s))),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _MySubmission extends StatelessWidget {
  const _MySubmission({required this.sub, required this.onEdit});

  final Map<String, dynamic> sub;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final status = (sub["status"] ?? "submitted").toString();
    final (label, color) = switch (status) {
      "checked" => ("Tekshirildi", Colors.green.shade700),
      "returned" => ("Qaytarildi", Colors.red.shade700),
      _ => ("Yuborilgan", Colors.blue.shade700),
    };
    final content = (sub["content"] ?? "").toString();
    final link = (sub["link"] ?? "").toString();
    final comment = (sub["teacher_comment"] ?? "").toString();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.check_circle_outline, size: 16, color: color),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontWeight: FontWeight.w600, color: color)),
            const Spacer(),
            TextButton.icon(
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text("Tahrirlash"),
            ),
          ],
        ),
        if (content.isNotEmpty) Text(content),
        if (link.isNotEmpty) Text("Havola: $link", style: TextStyle(color: Theme.of(context).colorScheme.primary)),
        if (comment.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text("O'qituvchi izohi: $comment", style: const TextStyle(fontStyle: FontStyle.italic)),
          ),
        Text("Yuborilgan: ${fmtTime(sub["submitted_at"])}", style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _SubmissionTile extends StatelessWidget {
  const _SubmissionTile({required this.sub, required this.onTap});

  final Map<String, dynamic> sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final student = sub["students"];
    final name = student is Map ? (student["full_name"]?.toString() ?? "") : "O'quvchi";
    final checked = sub["status"] == "checked";
    final content = (sub["content"] ?? "").toString();
    final link = (sub["link"] ?? "").toString();
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              checked ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 18,
              color: checked ? Colors.green.shade700 : Colors.grey.shade500,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (content.isNotEmpty) Text(content, maxLines: 2, overflow: TextOverflow.ellipsis),
                  if (link.isNotEmpty)
                    Text(link, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.primary)),
                  Text(fmtTime(sub["submitted_at"]), style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 18),
          ],
        ),
      ),
    );
  }
}

class _HomeworkDialog extends StatefulWidget {
  const _HomeworkDialog({required this.centerId, required this.teacherId, required this.groups});

  final String centerId;
  final String teacherId;
  final List<Map<String, dynamic>> groups;

  @override
  State<_HomeworkDialog> createState() => _HomeworkDialogState();
}

class _HomeworkDialogState extends State<_HomeworkDialog> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _desc = TextEditingController();
  String? _groupId;
  DateTime? _due;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.groups.length == 1) _groupId = widget.groups.first["id"].toString();
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _due ?? now.add(const Duration(days: 1)),
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _due = picked);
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
      String? due;
      if (_due != null) {
        due = "${_due!.year.toString().padLeft(4, "0")}-${_due!.month.toString().padLeft(2, "0")}-${_due!.day.toString().padLeft(2, "0")}";
      }
      await Supabase.instance.client.from("homework").insert({
        "center_id": widget.centerId,
        "group_id": _groupId,
        "teacher_id": widget.teacherId,
        "title": _title.text.trim(),
        "description": _desc.text.trim().isEmpty ? null : _desc.text.trim(),
        "due_date": due,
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
      title: const Text("Yangi uy vazifasi"),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _groupId,
                  decoration: const InputDecoration(labelText: "Guruh"),
                  items: widget.groups
                      .map((g) => DropdownMenuItem(
                            value: g["id"].toString(),
                            child: Text(g["name"]?.toString() ?? ""),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() => _groupId = v),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(labelText: "Mavzu / sarlavha"),
                  validator: (v) => (v == null || v.trim().length < 3) ? "Sarlavha kiriting" : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _desc,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: "Topshiriq matni (ixtiyoriy)"),
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: _pickDate,
                  borderRadius: BorderRadius.circular(12),
                  child: InputDecorator(
                    decoration: const InputDecoration(labelText: "Topshirish muddati (ixtiyoriy)", prefixIcon: Icon(Icons.event_outlined)),
                    child: Text(_due == null ? "Tanlanmagan" : "${_due!.day.toString().padLeft(2, "0")}.${_due!.month.toString().padLeft(2, "0")}.${_due!.year}"),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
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
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text("Saqlash"),
        ),
      ],
    );
  }
}

class _SubmitDialog extends StatefulWidget {
  const _SubmitDialog({required this.homeworkId, required this.studentId, this.existing});

  final String homeworkId;
  final String studentId;
  final Map<String, dynamic>? existing;

  @override
  State<_SubmitDialog> createState() => _SubmitDialogState();
}

class _SubmitDialogState extends State<_SubmitDialog> {
  final _content = TextEditingController();
  final _link = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _content.text = widget.existing?["content"]?.toString() ?? "";
    _link.text = widget.existing?["link"]?.toString() ?? "";
  }

  @override
  void dispose() {
    _content.dispose();
    _link.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final content = _content.text.trim();
    final link = _link.text.trim();
    if (content.isEmpty && link.isEmpty) {
      setState(() => _error = "Javob matnini yozing yoki havola qo'shing.");
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final c = Supabase.instance.client;
      final payload = {
        "content": content.isEmpty ? null : content,
        "link": link.isEmpty ? null : link,
      };
      final existing = widget.existing;
      if (existing == null) {
        await c.from("homework_submissions").insert({
          "homework_id": widget.homeworkId,
          "student_id": widget.studentId,
          ...payload,
        });
      } else {
        await c
            .from("homework_submissions")
            .update({...payload, "submitted_at": DateTime.now().toUtc().toIso8601String()})
            .eq("id", existing["id"]);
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
      title: Text(widget.existing == null ? "Javob yuborish" : "Javobni tahrirlash"),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _content,
                maxLines: 4,
                decoration: const InputDecoration(labelText: "Javob matni (ixtiyoriy)"),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _link,
                decoration: const InputDecoration(
                  labelText: "Havola (ixtiyoriy)",
                  hintText: "Rasm yoki fayl havolasi",
                  helperText: "Rasm/faylni Google Drive yoki Telegram'ga qo'yib, havolasini shu yerga qo'ying.",
                  helperMaxLines: 3,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ],
            ],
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
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text("Yuborish"),
        ),
      ],
    );
  }
}

class _CheckDialog extends StatefulWidget {
  const _CheckDialog({required this.sub, required this.checkerId});

  final Map<String, dynamic> sub;
  final String checkerId;

  @override
  State<_CheckDialog> createState() => _CheckDialogState();
}

class _CheckDialogState extends State<_CheckDialog> {
  late final TextEditingController _comment;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _comment = TextEditingController(text: widget.sub["teacher_comment"]?.toString() ?? "");
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _save(String status) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.from("homework_submissions").update({
        "status": status,
        "teacher_comment": _comment.text.trim().isEmpty ? null : _comment.text.trim(),
        "checked_by": widget.checkerId,
        "checked_at": DateTime.now().toUtc().toIso8601String(),
      }).eq("id", widget.sub["id"]);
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
    final student = widget.sub["students"];
    final name = student is Map ? (student["full_name"]?.toString() ?? "") : "";
    final content = (widget.sub["content"] ?? "").toString();
    final link = (widget.sub["link"] ?? "").toString();
    return AlertDialog(
      title: Text(name.isEmpty ? "Javobni tekshirish" : name),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (content.isNotEmpty) ...[
                const Text("Javob:", style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                SelectableText(content),
                const SizedBox(height: 8),
              ],
              if (link.isNotEmpty) ...[
                const Text("Havola:", style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                SelectableText(link),
                const SizedBox(height: 8),
              ],
              TextField(
                controller: _comment,
                maxLines: 3,
                decoration: const InputDecoration(labelText: "O'qituvchi izohi (ixtiyoriy)"),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text("Yopish"),
        ),
        OutlinedButton(
          onPressed: _saving ? null : () => _save("returned"),
          child: const Text("Qaytarish"),
        ),
        FilledButton(
          onPressed: _saving ? null : () => _save("checked"),
          child: _saving
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text("Tekshirildi"),
        ),
      ],
    );
  }
}
