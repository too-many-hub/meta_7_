import "package:flutter/material.dart";
import "package:supabase_flutter/supabase_flutter.dart";

import "../errors.dart";
import "../format.dart";
import "../theme.dart";
import "../widgets/error_retry.dart";

String _amount(dynamic v) {
  final n = (v as num?)?.toDouble() ?? 0;
  final isInt = n == n.roundToDouble();
  final s = isInt ? n.toInt().toString() : n.toStringAsFixed(2);
  return s.replaceAllMapped(
    RegExp(r"\B(?=(\d{3})+(?!\d))"),
    (m) => " ",
  );
}

class RewardsScreen extends StatefulWidget {
  const RewardsScreen({
    super.key,
    required this.centerId,
    required this.role,
  });

  final String centerId;
  final String role;

  @override
  State<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends State<RewardsScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;
  String _filter = "all";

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
          .from("rewards_fines")
          .select("id, kind, title, amount, reason, created_at, students(full_name)")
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

  List<Map<String, dynamic>> get _filtered {
    if (_filter == "all") return _rows;
    return _rows.where((r) => r["kind"] == _filter).toList();
  }

  Future<void> _openForm() async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _RewardFormDialog(centerId: widget.centerId),
    );
    if (saved == true) _load();
  }

  Future<void> _delete(Map<String, dynamic> row) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Yozuvni o'chirish"),
        content: Text("\"${row["title"]}\" yozuvini o'chirasizmi?"),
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
      await Supabase.instance.client.from("rewards_fines").delete().eq("id", row["id"]);
      if (mounted) _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final list = _filtered;
    return Scaffold(
      appBar: AppBar(title: const Text("Rag'bat va jarima")),
      floatingActionButton: _canEdit
          ? FloatingActionButton.extended(
              onPressed: _openForm,
              icon: const Icon(Icons.add),
              label: const Text("Yozuv qo'shish"),
            )
          : null,
      body: SeasonBackground(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  _chip("all", "Barchasi"),
                  const SizedBox(width: 8),
                  _chip("reward", "Rag'bat"),
                  const SizedBox(width: 8),
                  _chip("fine", "Jarima"),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? ErrorRetry(message: _error!, onRetry: _load)
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: list.isEmpty
                              ? ListView(
                                  physics: const AlwaysScrollableScrollPhysics(),
                                  padding: const EdgeInsets.all(24),
                                  children: const [
                                    EmptyNote(text: "Hozircha yozuv yo'q."),
                                  ],
                                )
                              : ListView(
                                  physics: const AlwaysScrollableScrollPhysics(),
                                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                                  children: list.map((r) => _card(theme, r)).toList(),
                                ),
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String value, String label) {
    return ChoiceChip(
      label: Text(label),
      selected: _filter == value,
      onSelected: (_) => setState(() => _filter = value),
    );
  }

  Widget _card(ThemeData theme, Map<String, dynamic> r) {
    final isReward = r["kind"] == "reward";
    final color = isReward ? Colors.green.shade700 : Colors.red.shade700;
    final bg = isReward ? Colors.green.shade50 : Colors.red.shade50;
    final student = r["students"];
    final name = student is Map ? (student["full_name"]?.toString() ?? "") : "";
    final reason = r["reason"]?.toString() ?? "";
    final amount = (r["amount"] as num?)?.toDouble() ?? 0;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: bg,
          child: Icon(
            isReward ? Icons.emoji_events_outlined : Icons.gavel_outlined,
            color: color,
          ),
        ),
        title: Text(r["title"]?.toString() ?? ""),
        subtitle: Text(
          [
            if (name.isNotEmpty) name,
            fmtTime(r["created_at"]),
            if (reason.isNotEmpty) reason,
          ].join(" · "),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (amount > 0)
              Text(
                "${isReward ? "+" : "−"}${_amount(amount)}",
                style: TextStyle(color: color, fontWeight: FontWeight.w700),
              ),
            if (_canEdit)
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

class _RewardFormDialog extends StatefulWidget {
  const _RewardFormDialog({required this.centerId});

  final String centerId;

  @override
  State<_RewardFormDialog> createState() => _RewardFormDialogState();
}

class _RewardFormDialogState extends State<_RewardFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  List<Map<String, dynamic>> _students = [];
  bool _optionsLoading = true;
  String _kind = "reward";
  String? _studentId;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadStudents();
  }

  Future<void> _loadStudents() async {
    try {
      final data = await Supabase.instance.client
          .from("students")
          .select("id, full_name")
          .eq("center_id", widget.centerId)
          .eq("is_active", true)
          .order("full_name");
      if (!mounted) return;
      setState(() {
        _students = List<Map<String, dynamic>>.from(data);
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
    _title.dispose();
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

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
      final amount = double.tryParse(_amount.text.trim().replaceAll(",", ".")) ?? 0;
      await c.from("rewards_fines").insert({
        "center_id": widget.centerId,
        "student_id": _studentId,
        "kind": _kind,
        "title": _title.text.trim(),
        "amount": amount,
        "reason": _reason.text.trim().isEmpty ? null : _reason.text.trim(),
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
      title: const Text("Rag'bat / jarima"),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: "reward",
                      label: Text("Rag'bat"),
                      icon: Icon(Icons.emoji_events_outlined),
                    ),
                    ButtonSegment(
                      value: "fine",
                      label: Text("Jarima"),
                      icon: Icon(Icons.gavel_outlined),
                    ),
                  ],
                  selected: {_kind},
                  onSelectionChanged: (s) => setState(() => _kind = s.first),
                ),
                const SizedBox(height: 12),
                if (_optionsLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: LinearProgressIndicator(),
                  )
                else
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
                TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(
                    labelText: "Nomi",
                    hintText: "Masalan: Eng faol o'quvchi",
                  ),
                  validator: (v) =>
                      (v == null || v.trim().length < 2) ? "Nomini kiriting" : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: "Summa (ixtiyoriy, so'm)",
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _reason,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: "Sabab / izoh (ixtiyoriy)",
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
