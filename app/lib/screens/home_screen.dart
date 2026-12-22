import "package:flutter/material.dart";
import "package:supabase_flutter/supabase_flutter.dart";

import "../errors.dart";
import "../format.dart";
import "../theme.dart";
import "../widgets/app_shell.dart";
import "../widgets/attendance_tile.dart";
import "../widgets/error_retry.dart";
import "ai_screen.dart";
import "applications_screen.dart";
import "chat_screen.dart";
import "dashboard_screen.dart";
import "devices_screen.dart";
import "events_screen.dart";
import "groups_screen.dart";
import "homework_screen.dart";
import "more_screen.dart";
import "staff_screen.dart";
import "students_screen.dart";
import "support_screen.dart";
import "theme_screen.dart";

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
    final centerId = _profile?["center_id"]?.toString();
    final profileId = _profile?["id"]?.toString() ?? "";
    final canUseAi = (role == "owner" || role == "admin") && centerId != null;
    return Scaffold(
      appBar: AppBar(
        title: Text("meta_7_ — ${roleLabel(role)}"),
        actions: [
          if (canUseAi)
            IconButton(
              tooltip: "AI yordamchi",
              icon: const Icon(Icons.smart_toy_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => _AiPage(
                    centerId: centerId,
                    profileId: profileId,
                    role: role,
                  ),
                ),
              ),
            ),
          IconButton(
            tooltip: "Tashqi ko'rinish",
            icon: const Icon(Icons.palette_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ThemeScreen()),
            ),
          ),
          IconButton(
            tooltip: "Yordam va aloqa",
            icon: const Icon(Icons.help_outline),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SupportScreen()),
            ),
          ),
          IconButton(
            tooltip: "Chiqish",
            icon: const Icon(Icons.logout),
            onPressed: _logout,
          ),
        ],
      ),
      body: SeasonBackground(child: _buildBody()),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return ErrorRetry(message: _error!, onRetry: _load);
    }
    final profile = _profile;
    if (profile == null) {
      return const SizedBox.shrink();
    }
    final role = profile["role"]?.toString() ?? "";
    final fullName = profile["full_name"]?.toString() ?? "";
    final profileId = profile["id"]?.toString() ?? "";
    final centerId = profile["center_id"]?.toString();

    switch (role) {
      case "owner":
        if (centerId == null) {
          return _CreateCenterForm(fullName: fullName, onCreated: _load);
        }
        return _CenterShell(centerId: centerId, fullName: fullName, role: role, profileId: profileId);
      case "admin":
        if (centerId == null) {
          return _MessageView(
            fullName: fullName,
            icon: Icons.hourglass_empty,
            message:
                "Sizga hali markaz biriktirilmagan. Markaz egasiga murojaat qiling.",
          );
        }
        return _CenterShell(centerId: centerId, fullName: fullName, role: role, profileId: profileId);
      case "teacher":
        if (centerId == null) {
          return _MessageView(
            fullName: fullName,
            icon: Icons.hourglass_empty,
            message:
                "Sizga hali markaz biriktirilmagan. Markaz direktoriga murojaat qiling.",
          );
        }
        return _TeacherShell(centerId: centerId, profileId: profileId, fullName: fullName);
      default:
        if (centerId == null) {
          return _StudentHome(fullName: fullName);
        }
        return _StudentShell(centerId: centerId, profileId: profileId, fullName: fullName);
    }
  }
}

/// Ega/direktor uchun AI yordamchi (alohida sahifa sifatida ochiladi).
class _AiPage extends StatelessWidget {
  const _AiPage({required this.centerId, required this.profileId, required this.role});

  final String centerId;
  final String profileId;
  final String role;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("AI yordamchi")),
      body: SeasonBackground(
        child: AiScreen(centerId: centerId, profileId: profileId, role: role),
      ),
    );
  }
}

// ---------- Ega / direktor: asosiy menyu ----------

class _CenterShell extends StatelessWidget {
  const _CenterShell({
    required this.centerId,
    required this.fullName,
    required this.role,
    required this.profileId,
  });

  final String centerId;
  final String fullName;
  final String role;
  final String profileId;

  @override
  Widget build(BuildContext context) {
    return AppShell(
      items: const [
        ShellItem(icon: Icons.dashboard_outlined, selected: Icons.dashboard, label: "Bosh sahifa"),
        ShellItem(icon: Icons.people_outline, selected: Icons.people, label: "O'quvchilar"),
        ShellItem(icon: Icons.groups_outlined, selected: Icons.groups, label: "Guruhlar"),
        ShellItem(icon: Icons.badge_outlined, selected: Icons.badge, label: "Xodimlar"),
        ShellItem(icon: Icons.memory_outlined, selected: Icons.memory, label: "Qurilmalar"),
        ShellItem(icon: Icons.campaign_outlined, selected: Icons.campaign, label: "E'lonlar"),
        ShellItem(icon: Icons.assignment_ind_outlined, selected: Icons.assignment_ind, label: "Arizalar"),
        ShellItem(icon: Icons.more_horiz_outlined, selected: Icons.more_horiz, label: "Boshqa"),
      ],
      pages: [
        DashboardScreen(centerId: centerId, fullName: fullName),
        StudentsScreen(centerId: centerId),
        GroupsScreen(centerId: centerId),
        StaffScreen(centerId: centerId, role: role, profileId: profileId),
        DevicesScreen(centerId: centerId),
        EventsScreen(centerId: centerId),
        ApplicationsScreen(centerId: centerId),
        MoreScreen(centerId: centerId, role: role, profileId: profileId),
      ],
    );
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
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            Text(
              fullName.isEmpty ? "Salom!" : "Salom, $fullName!",
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SeasonBadge(),
          ],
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

// ---------- O'qituvchi ----------

class _TeacherData {
  _TeacherData({required this.groups, required this.recent});

  final List<Map<String, dynamic>> groups;
  final List<Map<String, dynamic>> recent;
}

class _TeacherHome extends StatefulWidget {
  const _TeacherHome({required this.fullName});

  final String fullName;

  @override
  State<_TeacherHome> createState() => _TeacherHomeState();
}

class _TeacherHomeState extends State<_TeacherHome> {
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
        .select("id, kind, scanned_at, voided_at, void_reason, students(full_name)")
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
          return ErrorRetry(message: errorText(snap.error!), onRetry: _refresh);
        }
        final d = snap.data!;
        return RefreshIndicator(
          onRefresh: () async => _refresh(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Text(
                    widget.fullName.isEmpty ? "Salom!" : "Salom, ${widget.fullName}!",
                    style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SeasonBadge(),
                ],
              ),
              const SizedBox(height: 16),
              Text("Guruhlarim", style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              if (d.groups.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text("Sizga hali guruh biriktirilmagan. Direktorga murojaat qiling."),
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
                const EmptyNote(text: "Hozircha yozuv yo'q.")
              else
                ...d.recent.map((row) => AttendanceTile.fromRow(row)),
            ],
          ),
        );
      },
    );
  }
}

class _TeacherShell extends StatelessWidget {
  const _TeacherShell({required this.centerId, required this.profileId, required this.fullName});

  final String centerId;
  final String profileId;
  final String fullName;

  @override
  Widget build(BuildContext context) {
    return AppShell(
      items: const [
        ShellItem(icon: Icons.home_outlined, selected: Icons.home, label: "Asosiy"),
        ShellItem(icon: Icons.assignment_outlined, selected: Icons.assignment, label: "Vazifalar"),
        ShellItem(icon: Icons.chat_bubble_outline, selected: Icons.chat_bubble, label: "Chat"),
        ShellItem(icon: Icons.smart_toy_outlined, selected: Icons.smart_toy, label: "AI"),
        ShellItem(icon: Icons.more_horiz_outlined, selected: Icons.more_horiz, label: "Boshqa"),
      ],
      pages: [
        _TeacherHome(fullName: fullName),
        HomeworkScreen(centerId: centerId, role: "teacher", profileId: profileId),
        ChatScreen(centerId: centerId, profileId: profileId, role: "teacher"),
        AiScreen(centerId: centerId, profileId: profileId, role: "teacher"),
        MoreScreen(centerId: centerId, role: "teacher", profileId: profileId),
      ],
    );
  }
}

// ---------- O'quvchi ----------

class _StudentData {
  _StudentData({required this.me, required this.attendance});

  final Map<String, dynamic>? me;
  final List<Map<String, dynamic>> attendance;
}

class _StudentHome extends StatefulWidget {
  const _StudentHome({required this.fullName});

  final String fullName;

  @override
  State<_StudentHome> createState() => _StudentHomeState();
}

class _StudentHomeState extends State<_StudentHome> {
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
          .select("id, kind, scanned_at, voided_at, void_reason")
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
          return ErrorRetry(message: errorText(snap.error!), onRetry: _refresh);
        }
        final d = snap.data!;
        final me = d.me;
        return RefreshIndicator(
          onRefresh: () async => _refresh(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Text(
                    widget.fullName.isEmpty ? "Salom!" : "Salom, ${widget.fullName}!",
                    style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SeasonBadge(),
                ],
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
                  const EmptyNote(text: "Hozircha yozuv yo'q.")
                else
                  ...d.attendance.map(
                    (row) => AttendanceTile(
                      name: "",
                      kind: row["kind"]?.toString(),
                      scannedAt: row["scanned_at"],
                      voided: row["voided_at"] != null,
                      voidReason: row["void_reason"]?.toString(),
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

class _StudentShell extends StatelessWidget {
  const _StudentShell({required this.centerId, required this.profileId, required this.fullName});

  final String centerId;
  final String profileId;
  final String fullName;

  @override
  Widget build(BuildContext context) {
    return AppShell(
      items: const [
        ShellItem(icon: Icons.home_outlined, selected: Icons.home, label: "Asosiy"),
        ShellItem(icon: Icons.assignment_outlined, selected: Icons.assignment, label: "Vazifalar"),
        ShellItem(icon: Icons.chat_bubble_outline, selected: Icons.chat_bubble, label: "Chat"),
        ShellItem(icon: Icons.smart_toy_outlined, selected: Icons.smart_toy, label: "AI"),
        ShellItem(icon: Icons.more_horiz_outlined, selected: Icons.more_horiz, label: "Boshqa"),
      ],
      pages: [
        _StudentHome(fullName: fullName),
        HomeworkScreen(centerId: centerId, role: "student", profileId: profileId),
        ChatScreen(centerId: centerId, profileId: profileId, role: "student"),
        AiScreen(centerId: centerId, profileId: profileId, role: "student"),
        MoreScreen(centerId: centerId, role: "student", profileId: profileId),
      ],
    );
  }
}
