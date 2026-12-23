import "dart:typed_data";

import "package:flutter/material.dart";
import "package:image_picker/image_picker.dart";
import "package:supabase_flutter/supabase_flutter.dart";

import "../errors.dart";
import "../widgets/error_retry.dart";

class StudentsScreen extends StatefulWidget {
  const StudentsScreen({super.key, required this.centerId});

  final String centerId;

  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

class _GroupOption {
  const _GroupOption(this.id, this.name);

  final String id;
  final String name;
}

class _StudentsScreenState extends State<StudentsScreen> {
  List<Map<String, dynamic>> _students = [];
  List<_GroupOption> _groups = [];
  bool _loading = true;
  String? _error;
  String _query = "";
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _load();
    _subscribe();
  }

  void _subscribe() {
    final c = Supabase.instance.client;
    final channel = c.channel("center-${widget.centerId}-students");
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: "public",
      table: "students",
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
      final students = await c
          .from("students")
          .select(
              "id, full_name, student_code, nfc_uid, parent_name, parent_phone, is_active, face_photo_path, group_students(groups(id, name))")
          .eq("center_id", widget.centerId)
          .order("full_name");
      final groups = await c
          .from("groups")
          .select("id, name")
          .eq("center_id", widget.centerId)
          .order("name");
      if (!mounted) return;
      setState(() {
        _students = List<Map<String, dynamic>>.from(students);
        _groups = groups
            .map((g) => _GroupOption(g["id"].toString(), g["name"].toString()))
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

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _students;
    return _students.where((s) {
      final hay = [
        s["full_name"],
        s["student_code"],
        s["nfc_uid"],
        s["parent_name"],
        s["parent_phone"],
      ].map((v) => (v ?? "").toString().toLowerCase()).join(" ");
      return hay.contains(q);
    }).toList();
  }

  List<String> _studentGroups(Map<String, dynamic> s) {
    final links = s["group_students"];
    if (links is! List) return [];
    final names = <String>[];
    for (final link in links) {
      if (link is Map && link["groups"] is Map) {
        names.add(link["groups"]["name"].toString());
      }
    }
    return names;
  }

  String _suggestCode() {
    var max = 0;
    for (final s in _students) {
      final m =
          RegExp(r"(\d+)$").firstMatch((s["student_code"] ?? "").toString());
      if (m != null) {
        final n = int.tryParse(m.group(1)!) ?? 0;
        if (n > max) max = n;
      }
    }
    return "M7-${(max + 1).toString().padLeft(4, "0")}";
  }

  Future<void> _openForm({Map<String, dynamic>? student}) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _StudentFormDialog(
        centerId: widget.centerId,
        student: student,
        groups: _groups,
        nextCode: _suggestCode(),
      ),
    );
    if (saved == true) _load(silent: true);
  }

  Future<void> _delete(Map<String, dynamic> s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("O'quvchini o'chirish"),
        content: Text(
          "${s["full_name"]} ni ro'yxatdan o'chirasizmi?\n"
          "Davomat yozuvlari ham o'chadi.",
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
      await Supabase.instance.client.from("students").delete().eq("id", s["id"]);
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
    if (_error != null && _students.isEmpty) {
      return ErrorRetry(message: _error!, onRetry: () => _load());
    }
    final list = _filtered;
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text("O'quvchi qo'shish"),
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(silent: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            Text(
              "O'quvchilar",
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              "Jami: ${_students.length} ta. Qidirish: ism, ID, NFC yoki ota-ona.",
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                hintText: "Qidirish...",
                prefixIcon: Icon(Icons.search),
              ),
            ),
            const SizedBox(height: 12),
            if (list.isEmpty)
              EmptyNote(
                text: _students.isEmpty
                    ? "Hozircha o'quvchi yo'q. Qo'shish uchun tugmani bosing."
                    : "Hech narsa topilmadi.",
              ),
            ...list.map(
              (s) => _StudentCard(
                student: s,
                groups: _studentGroups(s),
                onEdit: () => _openForm(student: s),
                onDelete: () => _delete(s),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StudentCard extends StatelessWidget {
  const _StudentCard({
    required this.student,
    required this.groups,
    required this.onEdit,
    required this.onDelete,
  });

  final Map<String, dynamic> student;
  final List<String> groups;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final active = student["is_active"] == true;
    final nfc = (student["nfc_uid"] ?? "").toString();
    final parent = [student["parent_name"], student["parent_phone"]]
        .map((v) => (v ?? "").toString().trim())
        .where((v) => v.isNotEmpty)
        .join(" · ");
    final hasFace = (student["face_photo_path"] ?? "").toString().trim().isNotEmpty;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
        leading: CircleAvatar(
          backgroundColor:
              active ? Colors.blue.shade50 : Colors.grey.shade200,
          child: Icon(
            Icons.person_outline,
            color: active ? Colors.blue.shade700 : Colors.grey.shade600,
          ),
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                student["full_name"]?.toString() ?? "",
                style: const TextStyle(fontWeight: FontWeight.w600),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (!active) ...[
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  "Arxiv",
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                ),
              ),
            ],
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            Text(
              "ID: ${student["student_code"] ?? ""}"
              "${nfc.isEmpty ? "" : "  ·  NFC: $nfc"}",
            ),
            if (groups.isNotEmpty) Text("Guruh: ${groups.join(", ")}"),
            if (parent.isNotEmpty) Text("Ota-ona: $parent"),
            Text(
              hasFace ? "Yuz rasmi: bor" : "Yuz rasmi: yo'q (yuz bilan kirish uchun kerak)",
              style: TextStyle(
                fontSize: 12,
                color: hasFace ? Colors.green.shade700 : Colors.orange.shade800,
              ),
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

class _StudentFormDialog extends StatefulWidget {
  const _StudentFormDialog({
    required this.centerId,
    required this.groups,
    required this.nextCode,
    this.student,
  });

  final String centerId;
  final List<_GroupOption> groups;
  final String nextCode;
  final Map<String, dynamic>? student;

  @override
  State<_StudentFormDialog> createState() => _StudentFormDialogState();
}

class _StudentFormDialogState extends State<_StudentFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _code;
  late final TextEditingController _nfc;
  late final TextEditingController _parentName;
  late final TextEditingController _parentPhone;
  late bool _active;
  late Set<String> _selectedGroups;
  bool _saving = false;
  String? _error;
  List<String> _recentCards = [];
  Uint8List? _photoBytes;
  String? _existingPhotoPath;
  bool _picking = false;

  @override
  void initState() {
    super.initState();
    final s = widget.student;
    _name = TextEditingController(text: s?["full_name"]?.toString() ?? "");
    _code = TextEditingController(
        text: s?["student_code"]?.toString() ?? widget.nextCode);
    _nfc = TextEditingController(text: s?["nfc_uid"]?.toString() ?? "");
    _parentName =
        TextEditingController(text: s?["parent_name"]?.toString() ?? "");
    _parentPhone =
        TextEditingController(text: s?["parent_phone"]?.toString() ?? "");
    _active = s == null ? true : s["is_active"] == true;
    _existingPhotoPath = (s?["face_photo_path"] ?? "").toString().trim();
    _selectedGroups = {};
    final links = s?["group_students"];
    if (links is List) {
      for (final link in links) {
        if (link is Map && link["groups"] is Map) {
          _selectedGroups.add(link["groups"]["id"].toString());
        }
      }
    }
    _loadRecentCards();
  }

  /// Turniketda oxirgi 30 daqiqada o'qilgan, hali o'quvchiga biriktirilmagan kartalar.
  Future<void> _loadRecentCards() async {
    try {
      final rows = await Supabase.instance.client
          .from("unknown_scans")
          .select("uid, scanned_at")
          .eq("center_id", widget.centerId)
          .order("scanned_at", ascending: false)
          .limit(30);
      final now = DateTime.now();
      final seen = <String>{};
      final list = <String>[];
      for (final r in rows) {
        final uid = (r["uid"] ?? "").toString().trim().toUpperCase();
        if (uid.isEmpty || seen.contains(uid)) continue;
        final t = DateTime.tryParse((r["scanned_at"] ?? "").toString())?.toLocal();
        if (t != null && now.difference(t).inMinutes > 30) continue;
        seen.add(uid);
        list.add(uid);
        if (list.length >= 4) break;
      }
      if (!mounted) return;
      setState(() => _recentCards = list);
    } catch (_) {
      // Karta ro'yxatini olmasa ham forma ishlayveradi.
    }
  }

  Future<void> _pickPhoto() async {
    if (_picking) return;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text("Kameradan olish"),
              subtitle: const Text("O'quvchi kameraga to'g'ri qarashi kerak"),
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text("Galereyadan tanlash"),
              onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    setState(() => _picking = true);
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        preferredCameraDevice: CameraDevice.front,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.length > 5 * 1024 * 1024) {
        setState(() => _error = "Rasm hajmi 5 MB dan oshmasin.");
        return;
      }
      setState(() {
        _photoBytes = bytes;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = "Rasmni tanlab bo'lmadi: $e");
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    _nfc.dispose();
    _parentName.dispose();
    _parentPhone.dispose();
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
        "full_name": _name.text.trim(),
        "student_code": _code.text.trim(),
        "nfc_uid": _nfc.text.trim().isEmpty
            ? null
            : _nfc.text.trim().toUpperCase(),
        "parent_name":
            _parentName.text.trim().isEmpty ? null : _parentName.text.trim(),
        "parent_phone": _parentPhone.text.trim().isEmpty
            ? null
            : _parentPhone.text.trim(),
        "is_active": _active,
      };
      final existing = widget.student;
      final String studentId;
      if (existing == null) {
        final res =
            await c.from("students").insert(payload).select("id").single();
        studentId = res["id"].toString();
      } else {
        studentId = existing["id"].toString();
        payload.remove("center_id");
        await c.from("students").update(payload).eq("id", studentId);
      }
      if (_photoBytes != null) {
        final oldPath = _existingPhotoPath ?? "";
        // Har yangi rasm yangi nom bilan saqlanadi, shunda kiosk eski rasm
        // keshi bilan qolib ketmaydi.
        final path = "${widget.centerId}/${studentId}_"
            "${DateTime.now().millisecondsSinceEpoch}.jpg";
        await c.storage.from("student-faces").uploadBinary(
              path,
              _photoBytes!,
              fileOptions: const FileOptions(
                contentType: "image/jpeg",
                upsert: true,
              ),
            );
        await c.from("students").update({"face_photo_path": path}).eq("id", studentId);
        if (oldPath.isNotEmpty && oldPath != path) {
          try {
            await c.storage.from("student-faces").remove([oldPath]);
          } catch (_) {
            // Eski rasm o'chmasa ham yangi rasm saqlanadi.
          }
        }
      }
      await c.from("group_students").delete().eq("student_id", studentId);
      if (_selectedGroups.isNotEmpty) {
        await c.from("group_students").insert([
          for (final gid in _selectedGroups)
            {"group_id": gid, "student_id": studentId},
        ]);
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
      title: Text(widget.student == null
          ? "Yangi o'quvchi"
          : "O'quvchini tahrirlash"),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: "F.I.Sh"),
                  validator: (v) => (v == null || v.trim().length < 3)
                      ? "Ism va familiyani kiriting"
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _code,
                  decoration: const InputDecoration(
                    labelText: "ID raqam",
                    hintText: "Masalan: M7-0001",
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? "ID raqamni kiriting"
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _nfc,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: "Breloq (NFC karta) UID",
                    hintText: "Masalan: A1B2C3D4",
                    helperText:
                        "Yangi breloqni turniketda 1 marta o'qitib, pastda chiqadigan 'Yangi karta' dan tanlang yoki UID ni qo'lda yozing.",
                    helperMaxLines: 3,
                  ),
                ),
                if (_recentCards.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: _recentCards.map((uid) {
                      return ActionChip(
                        avatar: const Icon(Icons.nfc, size: 16),
                        label: Text("Yangi karta: $uid"),
                        onPressed: () => setState(() => _nfc.text = uid),
                      );
                    }).toList(),
                  ),
                ],
                const SizedBox(height: 14),
                Text("Yuz rasmi (yuz bilan kirish uchun)", style: theme.textTheme.labelLarge),
                const SizedBox(height: 4),
                Text(
                  "Bir kishilik, yaxshi yoritilgan, to'g'ri qaragan rasm bo'lsin. Rasm bo'lmasa, NFC yozuvi 2 daqiqadan keyin bekor qilinadi.",
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (_photoBytes != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.memory(
                          _photoBytes!,
                          width: 64,
                          height: 64,
                          fit: BoxFit.cover,
                        ),
                      )
                    else
                      Icon(
                        (_existingPhotoPath ?? "").isNotEmpty
                            ? Icons.face
                            : Icons.face_retouching_natural_outlined,
                        size: 36,
                        color: (_existingPhotoPath ?? "").isNotEmpty
                            ? Colors.green.shade700
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _photoBytes != null
                            ? "Yangi rasm tanlandi (saqlaganda yuklanadi)"
                            : ((_existingPhotoPath ?? "").isNotEmpty
                                ? "Rasm yuklangan"
                                : "Hozircha rasm yo'q"),
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _picking ? null : _pickPhoto,
                      icon: _picking
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.add_a_photo_outlined),
                      label: Text((_photoBytes != null || (_existingPhotoPath ?? "").isNotEmpty)
                          ? "Almashtirish"
                          : "Rasm tanlash"),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _parentName,
                  decoration: const InputDecoration(
                    labelText: "Ota-ona ismi (ixtiyoriy)",
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _parentPhone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: "Ota-ona telefoni (ixtiyoriy)",
                  ),
                ),
                const SizedBox(height: 14),
                Text("Guruhlar", style: theme.textTheme.labelLarge),
                const SizedBox(height: 6),
                if (widget.groups.isEmpty)
                  const Text(
                    "Hozircha guruh yo'q. Avval \"Guruhlar\" bo'limida guruh yarating.",
                    style: TextStyle(fontSize: 13),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: widget.groups.map((g) {
                      final on = _selectedGroups.contains(g.id);
                      return FilterChip(
                        label: Text(g.name),
                        selected: on,
                        onSelected: (v) => setState(() {
                          if (v) {
                            _selectedGroups.add(g.id);
                          } else {
                            _selectedGroups.remove(g.id);
                          }
                        }),
                      );
                    }).toList(),
                  ),
                const SizedBox(height: 4),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text("Faol"),
                  subtitle: const Text(
                    "O'chirilsa, o'quvchi arxivga o'tadi va NFC karta ishlamaydi.",
                  ),
                  value: _active,
                  onChanged: (v) => setState(() => _active = v),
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
