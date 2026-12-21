import "package:flutter/material.dart";
import "package:supabase_flutter/supabase_flutter.dart";

import "../errors.dart";
import "../format.dart";
import "../widgets/error_retry.dart";

/// Direktor/ega uchun arizalar ro'yxati: qabul qilish yoki rad etish.
class ApplicationsScreen extends StatefulWidget {
  const ApplicationsScreen({super.key, required this.centerId});

  final String centerId;

  @override
  State<ApplicationsScreen> createState() => _ApplicationsScreenState();
}

class _ApplicationsScreenState extends State<ApplicationsScreen> {
  List<Map<String, dynamic>> _applications = [];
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
    final channel = c.channel("center-${widget.centerId}-applications");
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: "public",
      table: "applications",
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
      final rows = await Supabase.instance.client
          .from("applications")
          .select("id, full_name, phone, child_name, child_birth_year, note, status, created_at")
          .eq("center_id", widget.centerId)
          .order("created_at", ascending: false);
      if (!mounted) return;
      setState(() {
        _applications = List<Map<String, dynamic>>.from(rows);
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

  Future<void> _setStatus(Map<String, dynamic> a, String status) async {
    try {
      await Supabase.instance.client.from("applications").update({
        "status": status,
        "handled_by": Supabase.instance.client.auth.currentUser?.id,
        "handled_at": DateTime.now().toUtc().toIso8601String(),
      }).eq("id", a["id"]);
      if (mounted) _load(silent: true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  Future<void> _delete(Map<String, dynamic> a) async {
    try {
      await Supabase.instance.client.from("applications").delete().eq("id", a["id"]);
      if (mounted) _load(silent: true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _applications.isEmpty) {
      return ErrorRetry(message: _error!, onRetry: () => _load());
    }
    final newCount = _applications.where((a) => a["status"] == "new").length;
    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Text("Arizalar", style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
            "Jami: ${_applications.length} ta · Yangi: $newCount ta. "
            "Ariza saytga kirish sahifasidagi \"Ariza qoldirish\" tugmasidan keladi.",
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          if (_applications.isEmpty)
            const EmptyNote(text: "Hozircha ariza yo'q.")
          else
            ..._applications.map((a) => _ApplicationCard(
                  app: a,
                  onAccept: () => _setStatus(a, "accepted"),
                  onReject: () => _setStatus(a, "rejected"),
                  onDelete: () => _delete(a),
                )),
        ],
      ),
    );
  }
}

class _ApplicationCard extends StatelessWidget {
  const _ApplicationCard({
    required this.app,
    required this.onAccept,
    required this.onReject,
    required this.onDelete,
  });

  final Map<String, dynamic> app;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final status = (app["status"] ?? "new").toString();
    final (label, color) = switch (status) {
      "accepted" => ("Qabul qilindi", Colors.green.shade700),
      "rejected" => ("Rad etildi", Colors.red.shade700),
      _ => ("Yangi", Colors.orange.shade800),
    };
    final year = app["child_birth_year"];
    final note = (app["note"] ?? "").toString();
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    (app["child_name"] ?? "").toString(),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color)),
                ),
                PopupMenuButton<String>(
                  onSelected: (v) {
                    if (v == "delete") onDelete();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: "delete",
                      child: Row(children: [Icon(Icons.delete_outline), SizedBox(width: 8), Text("O'chirish")]),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text("Ota-ona: ${app["full_name"] ?? ""} · ${app["phone"] ?? ""}"),
            if (year != null) Text("Tug'ilgan yil: $year"),
            if (note.isNotEmpty) Text("Izoh: $note"),
            Text("Kelgan vaqt: ${fmtTime(app["created_at"])}", style: Theme.of(context).textTheme.bodySmall),
            if (status == "new") ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  FilledButton.icon(
                    onPressed: onAccept,
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text("Qabul qilish"),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: onReject,
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text("Rad etish"),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
