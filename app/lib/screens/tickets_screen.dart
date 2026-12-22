import "package:flutter/material.dart";
import "package:supabase_flutter/supabase_flutter.dart";

import "../errors.dart";
import "../format.dart";
import "../theme.dart";
import "../widgets/error_retry.dart";

class TicketsScreen extends StatefulWidget {
  const TicketsScreen({
    super.key,
    required this.centerId,
    required this.role,
    required this.profileId,
  });

  final String centerId;
  final String role;
  final String profileId;

  @override
  State<TicketsScreen> createState() => _TicketsScreenState();
}

class _TicketsScreenState extends State<TicketsScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;
  String? _myStudentId;

  bool get _isStudent => widget.role == "student";
  bool get _canAnswer => !_isStudent;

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
      final c = Supabase.instance.client;
      if (_isStudent) {
        final me = await c
            .from("students")
            .select("id")
            .eq("profile_id", widget.profileId)
            .maybeSingle();
        _myStudentId = me?["id"]?.toString();
      }
      final data = await c
          .from("tickets")
          .select("id, subject, body, status, answer, answered_at, created_at, students(full_name)")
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

  Future<void> _openNew() async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _TicketFormDialog(
        centerId: widget.centerId,
        studentId: _myStudentId,
      ),
    );
    if (saved == true) _load();
  }

  Future<void> _openAnswer(Map<String, dynamic> row) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _AnswerDialog(ticket: row, profileId: widget.profileId),
    );
    if (saved == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canCreate = _isStudent && _myStudentId != null;
    return Scaffold(
      appBar: AppBar(title: const Text("Murojaatlar")),
      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              onPressed: _openNew,
              icon: const Icon(Icons.add),
              label: const Text("Savol yozish"),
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
                            children: const [EmptyNote(text: "Hozircha murojaat yo'q.")],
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
    final status = r["status"]?.toString() ?? "open";
    final answered = status == "answered" || status == "closed";
    final color = answered ? Colors.green.shade700 : Colors.orange.shade800;
    final bg = answered ? Colors.green.shade50 : Colors.orange.shade50;
    final label = status == "closed"
        ? "Yopilgan"
        : (status == "answered" ? "Javob berilgan" : "Yangi");
    final student = r["students"];
    final name = student is Map ? (student["full_name"]?.toString() ?? "") : "";
    final answer = r["answer"]?.toString() ?? "";
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _canAnswer ? () => _openAnswer(r) : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      r["subject"]?.toString() ?? "",
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                [if (name.isNotEmpty) name, fmtTime(r["created_at"])].join(" · "),
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 6),
              Text(r["body"]?.toString() ?? ""),
              if (answer.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Javob",
                        style: TextStyle(
                          color: Colors.green.shade800,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(answer),
                    ],
                  ),
                ),
              ],
              if (_canAnswer && status == "open") ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.tonal(
                    onPressed: () => _openAnswer(r),
                    child: const Text("Javob berish"),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TicketFormDialog extends StatefulWidget {
  const _TicketFormDialog({required this.centerId, required this.studentId});

  final String centerId;
  final String? studentId;

  @override
  State<_TicketFormDialog> createState() => _TicketFormDialogState();
}

class _TicketFormDialogState extends State<_TicketFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _subject = TextEditingController();
  final _body = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _subject.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    if (widget.studentId == null) {
      setState(() => _error = "O'quvchi profili topilmadi. Administratorga murojaat qiling.");
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.from("tickets").insert({
        "center_id": widget.centerId,
        "student_id": widget.studentId,
        "subject": _subject.text.trim(),
        "body": _body.text.trim(),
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
      title: const Text("O'qituvchiga savol"),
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
                  controller: _subject,
                  decoration: const InputDecoration(
                    labelText: "Mavzu",
                    hintText: "Masalan: Uy vazifasidagi 5-mashq",
                  ),
                  validator: (v) =>
                      (v == null || v.trim().length < 2) ? "Mavzuni kiriting" : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _body,
                  minLines: 3,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    labelText: "Savolingiz",
                    alignLabelWithHint: true,
                  ),
                  validator: (v) =>
                      (v == null || v.trim().length < 3) ? "Savolni yozing" : null,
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
              : const Text("Yuborish"),
        ),
      ],
    );
  }
}

class _AnswerDialog extends StatefulWidget {
  const _AnswerDialog({required this.ticket, required this.profileId});

  final Map<String, dynamic> ticket;
  final String profileId;

  @override
  State<_AnswerDialog> createState() => _AnswerDialogState();
}

class _AnswerDialogState extends State<_AnswerDialog> {
  late final TextEditingController _answer;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _answer = TextEditingController(text: widget.ticket["answer"]?.toString() ?? "");
  }

  @override
  void dispose() {
    _answer.dispose();
    super.dispose();
  }

  Future<void> _save({required bool close}) async {
    if (_saving) return;
    if (!close && _answer.text.trim().isEmpty) {
      setState(() => _error = "Javobni yozing.");
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final payload = <String, dynamic>{
        "status": close ? "closed" : "answered",
        "answered_by": widget.profileId,
        "answered_at": DateTime.now().toUtc().toIso8601String(),
      };
      if (_answer.text.trim().isNotEmpty) payload["answer"] = _answer.text.trim();
      await Supabase.instance.client
          .from("tickets")
          .update(payload)
          .eq("id", widget.ticket["id"]);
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
    final t = widget.ticket;
    return AlertDialog(
      title: Text(t["subject"]?.toString() ?? "Murojaat"),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(t["body"]?.toString() ?? ""),
              const Divider(height: 24),
              TextField(
                controller: _answer,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: "Javob",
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
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text("Bekor qilish"),
        ),
        OutlinedButton(
          onPressed: _saving ? null : () => _save(close: true),
          child: const Text("Javob berib yopish"),
        ),
        FilledButton(
          onPressed: _saving ? null : () => _save(close: false),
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
