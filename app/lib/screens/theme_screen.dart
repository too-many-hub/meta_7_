import "package:flutter/material.dart";

import "../theme.dart";

/// Foydalanuvchi ilova ko'rinishini (mavzu va kunduzgi/tungi rejim) tanlaydi.
/// Tanlov eslab qolinadi.
class ThemeScreen extends StatefulWidget {
  const ThemeScreen({super.key});

  @override
  State<ThemeScreen> createState() => _ThemeScreenState();
}

class _ThemeScreenState extends State<ThemeScreen> {
  Future<void> _pick(SeasonTheme t) async {
    await AppThemes.choose(t.id);
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("Ko'rinish: ${t.name}")),
    );
  }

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
    final currentId = AppThemes.current.id;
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
              "Mavzuni tanlang. Tanlov shu qurilmada eslab qolinadi.",
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth >= 760 ? 3 : (constraints.maxWidth >= 480 ? 2 : 1);
                final width = (constraints.maxWidth - (cols - 1) * 12) / cols;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: AppThemes.all.map((t) {
                    final selected = t.id == currentId;
                    return SizedBox(
                      width: width,
                      child: _ThemeCard(
                        theme: t,
                        selected: selected,
                        night: night,
                        onTap: () => _pick(t),
                      ),
                    );
                  }).toList(),
                );
              },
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

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.theme,
    required this.selected,
    required this.night,
    required this.onTap,
  });

  final SeasonTheme theme;
  final bool selected;
  final bool night;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? theme.accent : cs.outlineVariant,
            width: selected ? 2.2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 110,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: night
                      ? [theme.nightTopColor, theme.nightBottomColor]
                      : [theme.backgroundTop, theme.backgroundBottom],
                ),
              ),
              child: Center(
                child: CircleAvatar(
                  radius: 30,
                  backgroundColor: (night ? const Color(0xFF17243C) : Colors.white)
                      .withValues(alpha: 0.85),
                  child: Icon(theme.emblem, size: 32, color: theme.accent),
                ),
              ),
            ),
            Container(
              color: cs.surface,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          theme.name,
                          style: TextStyle(fontWeight: FontWeight.w700, color: cs.onSurface),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          theme.badge,
                          style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  if (selected)
                    Icon(Icons.check_circle, color: theme.accent)
                  else
                    Icon(Icons.radio_button_unchecked, color: cs.outline),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
