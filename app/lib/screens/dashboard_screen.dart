import "dart:async";

import "package:flutter/material.dart";
import "package:supabase_flutter/supabase_flutter.dart";

import "../errors.dart";
import "../theme.dart";
import "../widgets/attendance_tile.dart";
import "../widgets/error_retry.dart";

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.centerId,
    required this.fullName,
  });

  final String centerId;
  final String fullName;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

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

class _DashboardScreenState extends State<DashboardScreen> {
  _DashboardData? _data;
  bool _loading = true;
  String? _error;
  RealtimeChannel? _channel;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load();
    _subscribe();
  }

  void _subscribe() {
    final c = Supabase.instance.client;
    final channel = c.channel("center-${widget.centerId}-dashboard");
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: "public",
      table: "attendance",
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: "center_id",
        value: widget.centerId,
      ),
      callback: (_) {
        // Bir nechta tegish ketma-ket kelsa, bitta yuklash yetarli.
        _debounce?.cancel();
        _debounce = Timer(const Duration(milliseconds: 400), () {
          if (mounted) _load(silent: true);
        });
      },
    );
    channel.subscribe();
    _channel = channel;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    final channel = _channel;
    if (channel != null) {
      Supabase.instance.client.removeChannel(channel);
    }
    super.dispose();
  }

  Future<_DashboardData> _fetch() async {
    final c = Supabase.instance.client;
    final now = DateTime.now();
    final dayStart =
        DateTime(now.year, now.month, now.day).toUtc().toIso8601String();

    final center = await c
        .from("centers")
        .select("name, address")
        .eq("id", widget.centerId)
        .maybeSingle();
    final students = await c
        .from("students")
        .select("id")
        .eq("center_id", widget.centerId)
        .eq("is_active", true);
    final groups = await c
        .from("groups")
        .select("id")
        .eq("center_id", widget.centerId);
    final today = await c
        .from("attendance")
        .select("id")
        .eq("center_id", widget.centerId)
        .gte("scanned_at", dayStart);
    final devices = await c
        .from("devices")
        .select("id")
        .eq("center_id", widget.centerId);
    final recent = await c
        .from("attendance")
        .select("id, kind, scanned_at, voided_at, void_reason, students(full_name)")
        .eq("center_id", widget.centerId)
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

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final d = await _fetch();
      if (!mounted) return;
      setState(() {
        _data = d;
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final d = _data;
    if (_loading && d == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (d == null) {
      return ErrorRetry(
        message: _error ?? "Ma'lumot yuklanmadi.",
        onRetry: () => _load(),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cols = constraints.maxWidth >= 900 ? 4 : 2;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Text(
                    widget.fullName.isEmpty
                        ? "Salom!"
                        : "Salom, ${widget.fullName}!",
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SeasonBadge(),
                ],
              ),
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  leading: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.business, size: 20, color: theme.colorScheme.primary),
                  ),
                  title: Text(
                    d.centerName,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: d.centerAddress.isEmpty ? null : Text(d.centerAddress),
                ),
              ),
              const SizedBox(height: 12),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: cols,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: cols == 4 ? 2.45 : 1.75,
                children: [
                  _StatCard(
                    label: "O'quvchilar",
                    value: d.studentCount,
                    icon: Icons.people_outline,
                    tint: theme.colorScheme.primary,
                  ),
                  _StatCard(
                    label: "Guruhlar",
                    value: d.groupCount,
                    icon: Icons.groups_outlined,
                    tint: theme.colorScheme.tertiary,
                  ),
                  _StatCard(
                    label: "Bugungi davomat",
                    value: d.todayCount,
                    icon: Icons.how_to_reg_outlined,
                    tint: const Color(0xFF059669),
                  ),
                  _StatCard(
                    label: "Qurilmalar",
                    value: d.deviceCount,
                    icon: Icons.memory_outlined,
                    tint: const Color(0xFF7C3AED),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Text("Oxirgi davomat", style: theme.textTheme.titleMedium),
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.circle,
                            size: 8, color: Colors.green.shade600),
                        const SizedBox(width: 4),
                        Text(
                          "Jonli",
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.green.shade700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (d.recent.isEmpty)
                const EmptyNote(text: "Hozircha yozuv yo'q.")
              else
                ...d.recent.map((row) => AttendanceTile.fromRow(row)),
            ],
          );
        },
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.tint,
  });

  final String label;
  final int value;
  final IconData icon;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              tint.withValues(alpha: theme.brightness == Brightness.dark ? 0.22 : 0.14),
              theme.colorScheme.surface.withValues(alpha: 0.92),
            ],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 22, color: tint),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      "$value",
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: tint,
                        height: 1.05,
                      ),
                    ),
                    Text(
                      label,
                      style: theme.textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
