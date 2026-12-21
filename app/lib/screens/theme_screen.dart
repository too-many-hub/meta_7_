import "package:flutter/material.dart";

import "../theme.dart";

/// Foydalanuvchi ilova ko'rinishini (mavzu) tanlaydi. Tanlov eslab qolinadi.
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currentId = AppThemes.current.id;
    return Scaffold(
      appBar: AppBar(title: const Text("Tashqi ko'rinish")),
      body: SeasonBackground(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              "O'zingizga yoqqan ko'rinishni tanlang. Tanlov shu qurilmada eslab qolinadi.",
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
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

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.theme,
    required this.selected,
    required this.onTap,
  });

  final SeasonTheme theme;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? theme.accent : Colors.black12,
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
                  colors: [theme.backgroundTop, theme.backgroundBottom],
                ),
              ),
              child: Center(
                child: CircleAvatar(
                  radius: 30,
                  backgroundColor: Colors.white.withValues(alpha: 0.85),
                  child: Icon(theme.emblem, size: 32, color: theme.accent),
                ),
              ),
            ),
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          theme.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          theme.badge,
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ),
                  if (selected)
                    Icon(Icons.check_circle, color: theme.accent)
                  else
                    Icon(Icons.radio_button_unchecked, color: Colors.grey.shade400),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
