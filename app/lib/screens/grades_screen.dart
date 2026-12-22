import "package:flutter/material.dart";
import "package:supabase_flutter/supabase_flutter.dart";

import "../errors.dart";
import "../theme.dart";
import "../widgets/error_retry.dart";

String _num(dynamic v) {
  final n = (v as num?)?.toDouble();
  if (n == null) return "";
  if (n == n.roundToDouble()) return n.toInt().toString();
  return n.toStringAsFixed(1);
}

class GradesScreen extends StatefulWidget {
  const GradesScreen({
    super.key,
    required this.centerId,
    required this.role,
  });

  final String centerId;
  final String role;

  @override
  State<GradesScreen> createState() => _GradesScreenState();
}

class _GradesScreenState extends State<GradesScreen> {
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
          .from("grades")
          .select("id, subject, score, max_score, comment, graded_at, students(full_name), groups(name)")
          .eq("center_id", widget.centerId)
          .order("graded_at", ascending: false)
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
      builder: (_) => _GradeFormDialog(
        centerId: widget.centerId,
        role: widget.role,
      ),
    );
    if (saved == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text("Baholar")),
      floatingActionButton: _canAdd
          ? FloatingActionButton.extended(
              onPressed: _openForm,
              icon: const Icon(Icons.add),
              label: const Text("Baho qo'yish"),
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
                            children: const [EmptyNote(text: "Hozircha baho yo'q.")],
                          )
                        : ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                            children: _rows.map((r) => _gradeCard(theme, r)).toList(),
                          ),
                  ),
      ),
    );
  }

  Widget _gradeCard(ThemeData theme, Map<String, dynamic> r) {
    final student = r["students"];
    final name = student is Map ? (student["full_name"]?.toString() ?? "") : "";
    final group = r["groups"];
    final groupName = group is Map ? (group["name"]?.toString() ?? "") : "";
    final score = (r["score"] as num?)?.toDouble() ?? 0;
    final maxScore = (r["max_score"] as num?)?.toDouble() ?? 100;
    final ratio = maxScore <= 0 ? 0.0 : (score / maxScore).clamp(0.0, 1.0);
    final color = ratio >= 0.85
        ? Colors.green.shade700
        : (ratio >= 0.6 ? Colors.orange.shade800 : Colors.red.shade700);
    final subject = r["subject"]?.toString() ?? "";
    final comment = r["comment"]?.toString() ?? "";
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: color.withValues(alpha: 0.12),
              child: Text(
                _num(r["score"]),
                style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name.isEmpty ? "O'quvchi" : name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    "${subject.isEmpty ? "Baho" : subject} · ${_num(r["score"])}/${_num(r["max_score"])}"
                    "${groupName.isEmpty ? "" : " · $groupName"}",
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    (r["graded_at"]?.toString() ?? "").split(" ").first,
                    style: theme.textTheme.bodySmall,
                  ),
                  if (comment.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(comment),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GradeFormDialog extends StatefulWidget {
  const _GradeFormDialog({required this.centerId, required this.role});

  final String centerId;
  final String role;

  @override
  State<_GradeFormDialog> createState() => _GradeFormDialogState();
}

class _GradeFormDialogState extends State<_GradeFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _subject = TextEditingController();
  final _score = TextEditingController();
  final _maxScore = TextEditingController(text: "100");
  final _comment = TextEditingController();
  List<Map<String, dynamic>> _students = [];
  List<Map<String, dynamic>> _groups = [];
  bool _optionsLoading = true;
  String? _studentId;
  String? _groupId;
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadOptions();
  }

  Future<void> _loadOptions() async {
    try {
      final c = Supabase.instance.client;
      final students = await c
          .from("students")
          .select("id, full_name")
          .eq("center_id", widget.centerId)
          .eq("is_active", true)
          .order("full_name");
      final groups = await c
          .from("groups")
          .select("id, name")
          .eq("center_id", widget.centerId)
          .order("name");
      if (!mounted) return;
      setState(() {
        _students = List<Map<String, dynamic>>.from(students);
        _groups = List<Map<String, dynamic>>.from(groups);
        _optionsLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = errorText(e);
        _optionsLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _subject.dispose();
    _score.dispose();
    _maxScore.dispose();
    _comment.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  String _dateStr(DateTime d) =>
      "${d.year}-${d.month.toString().padLeft(2, "0")}-${d.day.toString().padLeft(2, "0")}";

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    if (_studentId == null) {
      setState(() => _error = "O'quvchini tanlang.");
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final c = Supabase.instance.client;
      await c.from("grades").insert({
        "center_id": widget.centerId,
        "student_id": _studentId,
        "group_id": _groupId,
        "teacher_id": c.auth.currentUser?.id,
        "subject": _subject.text.trim().isEmpty ? null : _subject.text.trim(),
        "score": double.parse(_score.text.trim().replaceAll(",", ".")),
        "max_score": double.parse(_maxScore.text.trim().replaceAll(",", ".")),
        "comment": _comment.text.trim().isEmpty ? null : _comment.text.trim(),
        "graded_at": _dateStr(_date),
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

  String? _scoreValidator(String? v) {
    final n = double.tryParse((v ?? "").trim().replaceAll(",", "."));
    if (n == null || n < 0) return "Son kiriting";
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text("Baho qo'yish"),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_optionsLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: LinearProgressIndicator(),
                  )
                else ...[
                  DropdownButtonFormField<String>(
                    value: _studentId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: "O'quvchi"),
                    items: _students
                        .map(
                          (s) => DropdownMenuItem(
                            value: s["id"].toString(),
                            child: Text(s["full_name"]?.toString() ?? ""),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _studentId = v),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: _groupId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: "Guruh (ixtiyoriy)"),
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
                ],
                const SizedBox(height: 12),
                TextFormField(
                  controller: _subject,
                  decoration: const InputDecoration(
                    labelText: "Fan / mavzu (ixtiyoriy)",
                    hintText: "Masalan: Ingliz tili",
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _score,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: "Baho"),
                        validator: _scoreValidator,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: _maxScore,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: "Maksimal"),
                        validator: _scoreValidator,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text("Sana: ${_dateStr(_date)}"),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _comment,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: "Izoh (ixtiyoriy)",
                    alignLabelWithHint: true,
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
