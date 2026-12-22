import "package:flutter/material.dart";

import "attendance_screen.dart";
import "face_kiosk_screen.dart";
import "grades_screen.dart";
import "lessons_screen.dart";
import "rewards_screen.dart";
import "schedule_screen.dart";
import "tickets_screen.dart";

/// Qo'shimcha bo'limlar menyusi: jadval, baholar, rag'bat/jarima, murojaatlar, onlayn darslar.
class MoreScreen extends StatelessWidget {
  const MoreScreen({
    super.key,
    required this.centerId,
    required this.role,
    required this.profileId,
  });

  final String centerId;
  final String role;
  final String profileId;

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isStudent = role == "student";
    final tiles = <Widget>[
      if (!isStudent)
        _tile(
          context,
          icon: Icons.how_to_reg_outlined,
          title: "Davomat",
          subtitle: "Kirish/chiqish yozuvlari, xatoni bekor qilish, hisobotni ulash",
          page: AttendanceScreen(centerId: centerId, role: role),
        ),
      if (!isStudent)
        _tile(
          context,
          icon: Icons.face_retouching_natural_outlined,
          title: "Yuz bilan tasdiqlash",
          subtitle: "Planshet rejimi: kamera yuzni tekshiradi",
          page: FaceKioskScreen(centerId: centerId, role: role),
        ),
      _tile(
        context,
        icon: Icons.schedule_outlined,
        title: "Dars jadvali",
        subtitle: "Haftalik dars vaqtlari",
        page: ScheduleScreen(centerId: centerId, role: role),
      ),
      _tile(
        context,
        icon: Icons.grade_outlined,
        title: "Baholar",
        subtitle: isStudent ? "Mening natijalarim" : "O'zlashtirish baholari",
        page: GradesScreen(centerId: centerId, role: role),
      ),
      _tile(
        context,
        icon: Icons.emoji_events_outlined,
        title: "Rag'bat va jarima",
        subtitle: isStudent ? "Mening rag'batlarim" : "Rag'bat va jarimalar ro'yxati",
        page: RewardsScreen(centerId: centerId, role: role),
      ),
      _tile(
        context,
        icon: Icons.help_center_outlined,
        title: "Murojaatlar",
        subtitle: isStudent ? "O'qituvchiga savol yozish" : "O'quvchilar savollari va javoblari",
        page: TicketsScreen(centerId: centerId, role: role, profileId: profileId),
      ),
      _tile(
        context,
        icon: Icons.videocam_outlined,
        title: "Onlayn darslar",
        subtitle: "Dars havolalari",
        page: LessonsScreen(centerId: centerId, role: role),
      ),
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          "Qo'shimcha bo'limlar",
          style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        ...tiles,
      ],
    );
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget page,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _open(context, page),
      ),
    );
  }
}
