import "dart:math";

import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:supabase_flutter/supabase_flutter.dart";

import "../errors.dart";
import "../format.dart";
import "../widgets/error_retry.dart";

class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key, required this.centerId});

  final String centerId;

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  List<Map<String, dynamic>> _devices = [];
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
    final channel = c.channel("center-${widget.centerId}-devices");
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: "public",
      table: "devices",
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
      final devices = await Supabase.instance.client
          .from("devices")
          .select("id, name, location, is_active, last_seen_at, created_at")
          .eq("center_id", widget.centerId)
          .order("created_at", ascending: false);
      if (!mounted) return;
      setState(() {
        _devices = List<Map<String, dynamic>>.from(devices);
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

  String _randomKey() {
    final rnd = Random.secure();
    final bytes = List<int>.generate(20, (_) => rnd.nextInt(256));
    return "m7-${bytes.map((b) => b.toRadixString(16).padLeft(2, "0")).join()}";
  }

  Future<void> _openForm({Map<String, dynamic>? device}) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _DeviceFormDialog(
        centerId: widget.centerId,
        device: device,
        generateKey: _randomKey,
      ),
    );
    if (saved == true) _load(silent: true);
  }

  Future<void> _delete(Map<String, dynamic> d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Qurilmani o'chirish"),
        content: Text(
          "\"${d["name"]}\" qurilmasini o'chirasizmi?\n"
          "Shu kalit bilan NFC tegishlar endi ishlamaydi.",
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
      await Supabase.instance.client.from("devices").delete().eq("id", d["id"]);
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
    if (_error != null && _devices.isEmpty) {
      return ErrorRetry(message: _error!, onRetry: () => _load());
    }
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add),
        label: const Text("Qurilma qo'shish"),
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(silent: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            Text(
              "Qurilmalar",
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              "NFC turniket qurilmalari. Har bir qurilmaga alohida kalit beriladi.",
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (_devices.isEmpty)
              const EmptyNote(
                text: "Hozircha qurilma yo'q. Qo'shish uchun tugmani bosing.",
              ),
            ..._devices.map(
              (d) => _DeviceCard(
                device: d,
                onEdit: () => _openForm(device: d),
                onDelete: () => _delete(d),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeviceCard extends StatelessWidget {
  const _DeviceCard({
    required this.device,
    required this.onEdit,
    required this.onDelete,
  });

  final Map<String, dynamic> device;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final active = device["is_active"] == true;
    final location = (device["location"] ?? "").toString();
    final lastSeen = device["last_seen_at"];
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
        leading: CircleAvatar(
          backgroundColor:
              active ? Colors.teal.shade50 : Colors.grey.shade200,
          child: Icon(
            Icons.memory_outlined,
            color: active ? Colors.teal.shade700 : Colors.grey.shade600,
          ),
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                device["name"]?.toString() ?? "",
                style: const TextStyle(fontWeight: FontWeight.w600),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: active ? Colors.green.shade50 : Colors.grey.shade200,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                active ? "Faol" : "O'chirilgan",
                style: TextStyle(
                  fontSize: 11,
                  color: active ? Colors.green.shade700 : Colors.grey.shade700,
                ),
              ),
            ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            if (location.isNotEmpty) Text("Joy: $location"),
            Text(
              lastSeen == null
                  ? "Hali ulanmagan"
                  : "Oxirgi aloqa: ${fmtTime(lastSeen)}",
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

class _DeviceFormDialog extends StatefulWidget {
  const _DeviceFormDialog({
    required this.centerId,
    required this.generateKey,
    this.device,
  });

  final String centerId;
  final String Function() generateKey;
  final Map<String, dynamic>? device;

  @override
  State<_DeviceFormDialog> createState() => _DeviceFormDialogState();
}

class _DeviceFormDialogState extends State<_DeviceFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _location;
  late bool _active;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final d = widget.device;
    _name = TextEditingController(text: d?["name"]?.toString() ?? "");
    _location = TextEditingController(text: d?["location"]?.toString() ?? "");
    _active = d == null ? true : d["is_active"] == true;
  }

  @override
  void dispose() {
    _name.dispose();
    _location.dispose();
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
      final name = _name.text.trim();
      final location =
          _location.text.trim().isEmpty ? null : _location.text.trim();
      final existing = widget.device;
      if (existing == null) {
        final key = widget.generateKey();
        await c.rpc("create_device", params: {
          "p_center_id": widget.centerId,
          "p_name": name,
          "p_location": location,
          "p_key": key,
        });
        if (!mounted) return;
        await _showKey(name, key);
        if (!mounted) return;
        Navigator.of(context).pop(true);
      } else {
        await c.from("devices").update({
          "name": name,
          "location": location,
          "is_active": _active,
        }).eq("id", existing["id"]);
        if (!mounted) return;
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = errorText(e);
        _saving = false;
      });
    }
  }

  Future<void> _showKey(String name, String key) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Qurilma kaliti"),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("\"$name\" qurilmasi yaratildi."),
              const SizedBox(height: 8),
              const Text(
                "Bu kalitni ESP32 kodidagi DEVICE_KEY maydoniga yozing. "
                "Kalit faqat hozir ko'rsatiladi, keyin qayta ko'rsatilmaydi.",
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SelectableText(
                  key,
                  style: const TextStyle(
                    fontFamily: "monospace",
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: key));
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text("Kalit nusxalandi.")),
                );
              }
            },
            child: const Text("Nusxalash"),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Tushunarli"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isNew = widget.device == null;
    return AlertDialog(
      title: Text(isNew ? "Yangi qurilma" : "Qurilmani tahrirlash"),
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
                  decoration: const InputDecoration(
                    labelText: "Qurilma nomi",
                    hintText: "Masalan: Turniket 1",
                  ),
                  validator: (v) => (v == null || v.trim().length < 2)
                      ? "Qurilma nomini kiriting"
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _location,
                  decoration: const InputDecoration(
                    labelText: "Joyi (ixtiyoriy)",
                    hintText: "Masalan: Kirish eshigi",
                  ),
                ),
                if (!isNew) ...[
                  const SizedBox(height: 4),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text("Faol"),
                    subtitle: const Text(
                      "O'chirilsa, bu qurilma orqali NFC tegish qabul qilinmaydi.",
                    ),
                    value: _active,
                    onChanged: (v) => setState(() => _active = v),
                  ),
                ] else ...[
                  const SizedBox(height: 12),
                  Text(
                    "Saqlaganda qurilma uchun maxsus kalit yaratiladi va bir marta ko'rsatiladi.",
                    style: theme.textTheme.bodySmall,
                  ),
                ],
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
              : Text(isNew ? "Yaratish" : "Saqlash"),
        ),
      ],
    );
  }
}
