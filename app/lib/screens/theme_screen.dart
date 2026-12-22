import "package:flutter/material.dart";

import "../theme.dart";

/// Foydalanuvchi ilovaning kunduzgi yoki tungi rejimini tanlaydi.
/// Mavzu — "Qish"; tanlov eslab qolinadi.
class ThemeScreen extends StatefulWidget {
  const ThemeScreen({super.key});

  @override
  State<ThemeScreen> createState() => _ThemeScreenState();
}

class _ThemeScreenState extends State<ThemeScreen> {
  Future<void> _pickNight(bool night) async {
    await AppThemes.setNight(night);
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(night ? "Tungi rejim yoqildi" : "Kunduzgi rejim yoqildi")),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final night = AppThemes.isNight;
    return Scaffold(
      appBar: AppBar(title: const Text("Tashqi ko'rinish")),
      body: SeasonBackground(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              "Rejimni tanlang: kunduzgi yoki tungi.",
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _ModeCard(
                    icon: Icons.wb_sunny_outlined,
                    title: "Kunduzgi",
                    selected: !night,
                    onTap: () => _pickNight(false),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ModeCard(
                    icon: Icons.nightlight_round,
                    title: "Tungi",
                    selected: night,
                    onTap: () => _pickNight(true),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              "Mavzu: Qish. Qor barcha bo'limlarda yog'adi va yuqori chetda sekin to'planadi.",
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.icon,
    required this.title,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.16)
              : theme.colorScheme.surface.withValues(alpha: 0.82),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? accent : theme.colorScheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: selected ? accent : theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: selected ? accent : theme.colorScheme.onSurface,
                ),
              ),
            ),
            if (selected) Icon(Icons.check_circle, color: accent),
          ],
        ),
      ),
    );
  }
}
