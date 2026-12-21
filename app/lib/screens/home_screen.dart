import "package:flutter/material.dart";
import "package:supabase_flutter/supabase_flutter.dart";

import "../errors.dart";
import "../format.dart";

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _profile;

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
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser!.id;
      final data = await client
          .from("profiles")
          .select("id, role, full_name, phone, center_id")
          .eq("id", uid)
          .maybeSingle();
      if (data == null) {
        throw Exception("Profil topilmadi. Qayta kiring.");
      }
      if (!mounted) return;
      setState(() {
        _profile = data;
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

  Future<void> _logout() async {
    await Supabase.instance.client.auth.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final role = _profile?["role"]?.toString() ?? "";
    return Scaffold(
      appBar: AppBar(
        title: Text("meta_7_ — ${roleLabel(role)}"),
        actions: [
          IconButton(
            tooltip: "Chiqish",
            icon: const Icon(Icons.logout),
            onPressed: _logout,
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: _load, child: const Text("Qayta urinish")),
            ],
          ),
        ),
      );
    }
    final profile = _profile;
    if (profile == null) {
      return const SizedBox.shrink();
    }
    final role = profile["role"]?.toString() ?? "";
    final fullName = profile["full_name"]?.toString() ?? "";
    final centerId = profile["center_id"]?.toString();

    switch (role) {
      case "owner":
        if (centerId == null) {
          return _CreateCenterForm(fullName: fullName, onCreated: _load);
        }
        return _DashboardView(centerId: centerId, fullName: fullName);
      case "admin":
        if (centerId == null) {
          return _MessageView(
            fullName: fullName,
            icon: Icons.hourglass_empty,
            message: "Sizga hali markaz biriktirilmagan. Markaz egasiga murojaat qiling.",
          );
        }
        return _DashboardView(centerId: centerId, fullName: fullName);
      case "teacher":
        return _TeacherView(fullName: fullName);
      default:
        return _StudentView(fullName: fullName);
    }
  }
}

class _MessageView extends StatelessWidget {
  const _MessageView({
    required this.fullName,
    required this.icon,
    required this.message,
  });

  final String fullName;
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          fullName.isEmpty ? "Salom!" : "Salom, $fullName!",
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 24),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Icon(icon, size: 48),
                const SizedBox(height: 12),
                Text(message, textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ---------- Ega: markaz yaratish ----------

class _CreateCenterForm extends StatefulWidget {
  const _CreateCenterForm({required this.fullName, required this.onCreated});

  final String fullName;
  final Future<void> Function() onCreated;

  @override
  State<_CreateCenterForm> createState() => _CreateCenterFormState();
}

class _CreateCenterFormState extends State<_CreateCenterForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _address = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading) return;
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.rpc("create_center", params: {
        "p_name": _name.text.trim(),
        "p_address": _address.text.trim().isEmpty ? null : _address.text.trim(),
      });
      await widget.onCreated();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = errorText(e));
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          widget.fullName.isEmpty ? "Salom!" : "Salom, ${widget.fullName}!",
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        const Text("Siz tizimning egasisiz. Avval o'quv markazingizni yarating."),
        const SizedBox(height: 24),
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _name,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: "Markaz nomi",
                  prefixIcon: Icon(Icons.business_outlined),
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().length < 2) ? "Markaz nomini kiriting" : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _address,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                decoration: const InputDecoration(
                  labelText: "Manzil (ixtiyoriy)",
                  prefixIcon: Icon(Icons.place_outlined),
                  border: OutlineInputBorder(),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _loading ? null : _submit,
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                child: _loading
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text("Markaz yaratish"),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------- Owner / admin: markaz boshqaruv paneli ----------

class _DashboardData {
  _DashboardData({
    required this.centerName,
    required this.centerAddress,
    required this.studentCount,
    required this.groupCount,
    required this.todayCount,
    required this.deviceCount,
    required this.recent,
  });

  final String centerName;
  final String centerAddress;
  final int studentCount;
  final int groupCount;
  final int todayCount;
  final int deviceCount;
  final List<Map<String, dynamic>> recent;
}

class _DashboardView extends StatefulWidget {
  const _DashboardView({required this.centerId, required this.fullName});

  final String centerId;
  final String fullName;

  @override
  State<_DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<_DashboardView> {
  late Future<_DashboardData> _future;

  @override
  void initState() {
    super.initState();
    _future = _fetch();
  }

  Future<_DashboardData> _fetch() async {
    final c = Supabase.instance.client;
    final now = DateTime.now();
    final dayStart = DateTime(now.year, now.month, now.day).toUtc().toIso8601String();

    final center = await c
        .from("centers")
        .select("name, address")
        .eq("id", widget.centerId)
        .maybeSingle();
    final students = await c.from("students").select("id").eq("is_active", true);
    final groups = await c.from("groups").select("id");
    final today = await c.from("attendance").select("id").gte("scanned_at", dayStart);
    final devices = await c.from("devices").select("id");
    final recent = await c
        .from("attendance")
        .select("id, kind, scanned_at, students(full_name)")
        .order("scanned_at", ascending: false)
        .limit(20);

    return _DashboardData(
      centerName: center?["name"]?.toString() ?? "Markaz",
      centerAddress: center?["address"]?.toString() ?? "",
      studentCount: students.length,
      groupCount: groups.length,
      todayCount: today.length,
      deviceCount: devices.length,
      recent: recent,
    );
  }

  void _refresh() {
    setState(() => _future = _fetch());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder<_DashboardData>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(errorText(snap.error!), textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: _refresh, child: const Text("Qayta urinish")),
                ],
              ),
            ),
          );
        }
        final d = snap.data!;
        return RefreshIndicator(
          onRefresh: () async => _refresh(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                widget.fullName.isEmpty ? "Salom!" : "Salom, ${widget.fullName}!",
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.business),
                  title: Text(d.centerName, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: d.centerAddress.isEmpty ? null : Text(d.centerAddress),
                ),
              ),
              const SizedBox(height: 8),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.5,
                children: [
                  _StatCard(label: "O'quvchilar", value: d.studentCount, icon: Icons.people_outline),
                  _StatCard(label: "Guruhlar", value: d.groupCount, icon: Icons.groups_outlined),
                  _StatCard(label: "Bugungi davomat", value: d.todayCount, icon: Icons.how_to_reg_outlined),
                  _StatCard(label: "Qurilmalar", value: d.deviceCount, icon: Icons.memory_outlined),
                ],
              ),
              const SizedBox(height: 20),
              Text("Oxirgi davomat", style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              if (d.recent.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text("Hozircha yozuv yo'q."),
                )
              else
                ...d.recent.map((row) => _AttendanceTile.fromRow(row)),
            ],
          ),
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value, required this.icon});

  final String label;
  final int value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: theme.colorScheme.primary),
            const Spacer(),
            Text("$value", style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
            Text(label, style: theme.textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }
}

class _AttendanceTile extends StatelessWidget {
  const _AttendanceTile({required this.name, required this.kind, required this.scannedAt});

  factory _AttendanceTile.fromRow(Map<String, dynamic> row) {
    final student = row["students"];
    final name = student is Map ? (student["full_name"]?.toString() ?? "") : "";
    return _AttendanceTile(
      name: name,
      kind: row["kind"]?.toString(),
      scannedAt: row["scanned_at"],
    );
  }

  final String name;
  final String? kind;
  final dynamic scannedAt;

  @override
  Widget build(BuildContext context) {
    final isIn = kind == "in";
    final isOut = kind == "out";
    final label = isIn ? "Kirdi" : (isOut ? "Chiqdi" : "—");
    final color = isIn
        ? Colors.green.shade700
        : (isOut ? Colors.orange.shade800 : Colors.grey.shade700);
    final bg = isIn
        ? Colors.green.shade50
        : (isOut ? Colors.orange.shade50 : Colors.grey.shade200);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: bg,
          child: Icon(isIn ? Icons.login : Icons.logout, color: color),
        ),
        title: Text(name.isEmpty ? label : name),
        subtitle: name.isEmpty ? null : Text(label),
        trailing: Text(fmtTime(scannedAt)),
      ),
    );
  }
}

// ---------- O'qituvchi: guruhlar va davomat ----------

class _TeacherData {
  _TeacherData({required this.groups, required this.recent});

  final List<Map<String, dynamic>> groups;
  final List<Map<String, dynamic>> recent;
}

class _TeacherView extends StatefulWidget {
  const _TeacherView({required this.fullName});

  final String fullName;

  @override
  State<_TeacherView> createState() => _TeacherViewState();
}

class _TeacherViewState extends State<_TeacherView> {
  late Future<_TeacherData> _future;

  @override
  void initState() {
    super.initState();
    _future = _fetch();
  }

  Future<_TeacherData> _fetch() async {
    final c = Supabase.instance.client;
    final groups = await c.from("groups").select("id, name, room").order("name");
    final recent = await c
        .from("attendance")
        .select("id, kind, scanned_at, students(full_name)")
        .order("scanned_at", ascending: false)
        .limit(20);
    return _TeacherData(groups: groups, recent: recent);
  }

  void _refresh() {
    setState(() => _future = _fetch());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder<_TeacherData>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(errorText(snap.error!), textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: _refresh, child: const Text("Qayta urinish")),
                ],
              ),
            ),
          );
        }
        final d = snap.data!;
        return RefreshIndicator(
          onRefresh: () async => _refresh(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                widget.fullName.isEmpty ? "Salom!" : "Salom, ${widget.fullName}!",
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              Text("Guruhlar", style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              if (d.groups.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text("Hozircha guruh yo'q."),
                )
              else
                ...d.groups.map(
                  (g) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: const Icon(Icons.groups_outlined),
                      title: Text(g["name"]?.toString() ?? ""),
                      subtitle: (g["room"]?.toString() ?? "").isEmpty
                          ? null
                          : Text("Xona: ${g["room"]}"),
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              Text("Oxirgi davomat", style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              if (d.recent.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text("Hozircha yozuv yo'q."),
                )
              else
                ...d.recent.map((row) => _AttendanceTile.fromRow(row)),
            ],
          ),
        );
      },
    );
  }
}

// ---------- O'quvchi: o'z ma'lumoti va davomati ----------

class _StudentData {
  _StudentData({required this.me, required this.attendance});

  final Map<String, dynamic>? me;
  final List<Map<String, dynamic>> attendance;
}

class _StudentView extends StatefulWidget {
  const _StudentView({required this.fullName});

  final String fullName;

  @override
  State<_StudentView> createState() => _StudentViewState();
}

class _StudentViewState extends State<_StudentView> {
  late Future<_StudentData> _future;

  @override
  void initState() {
    super.initState();
    _future = _fetch();
  }

  Future<_StudentData> _fetch() async {
    final c = Supabase.instance.client;
    final uid = c.auth.currentUser!.id;
    final me = await c
        .from("students")
        .select("id, full_name, student_code, nfc_uid")
        .eq("profile_id", uid)
        .maybeSingle();
    List<Map<String, dynamic>> att = [];
    if (me != null) {
      att = await c
          .from("attendance")
          .select("id, kind, scanned_at")
          .order("scanned_at", ascending: false)
          .limit(50);
    }
    return _StudentData(me: me, attendance: att);
  }

  void _refresh() {
    setState(() => _future = _fetch());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder<_StudentData>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(errorText(snap.error!), textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: _refresh, child: const Text("Qayta urinish")),
                ],
              ),
            ),
          );
        }
        final d = snap.data!;
        final me = d.me;
        return RefreshIndicator(
          onRefresh: () async => _refresh(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                widget.fullName.isEmpty ? "Salom!" : "Salom, ${widget.fullName}!",
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              if (me == null)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      "Sizga hali o'quvchi profili biriktirilmagan. "
                      "Markaz administratoriga murojaat qiling.",
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              else ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          me["full_name"]?.toString() ?? "",
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 8),
                        Text("ID: ${me["student_code"] ?? ""}"),
                        Text("NFC karta: ${me["nfc_uid"] ?? "—"}"),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text("Mening davomatim", style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                if (d.attendance.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text("Hozircha yozuv yo'q."),
                  )
                else
                  ...d.attendance.map(
                    (row) => _AttendanceTile(
                      name: "",
                      kind: row["kind"]?.toString(),
                      scannedAt: row["scanned_at"],
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}
