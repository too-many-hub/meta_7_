import "package:flutter/material.dart";

import "../theme.dart";

class ShellItem {
  const ShellItem({required this.icon, required this.selected, required this.label});

  final IconData icon;
  final IconData selected;
  final String label;
}

/// Ilova asosiy ramkasi: keng ekranda yon panel (NavigationRail),
/// telefonda pastki menyu (NavigationBar). Sahifalar almashganda holati saqlanadi.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.items, required this.pages});

  final List<ShellItem> items;
  final List<Widget> pages;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  void _select(int i) {
    if (i == _index) return;
    // Bo'lim almashganda yuqorida to'plangan qor supurilib tushadi.
    AppThemes.sweep();
    // AI chat kabi ekranlar shu signal bilan suhbatni tozalaydi.
    AppThemes.sectionTick.value++;
    setState(() => _index = i);
  }

  @override
  Widget build(BuildContext context) {
    final safeIndex = _index.clamp(0, widget.pages.length - 1);
    final body = IndexedStack(index: safeIndex, children: widget.pages);
    final wide = MediaQuery.sizeOf(context).width >= 900;

    if (wide) {
      return Row(
        children: [
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: NavigationRail(
                      selectedIndex: safeIndex,
                      onDestinationSelected: _select,
                      labelType: NavigationRailLabelType.all,
                      destinations: [
                        for (final it in widget.items)
                          NavigationRailDestination(
                            icon: Icon(it.icon),
                            selectedIcon: Icon(it.selected),
                            label: Text(it.label),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: body),
        ],
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: safeIndex,
        onDestinationSelected: _select,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: [
          for (final it in widget.items)
            NavigationDestination(
              icon: Icon(it.icon),
              selectedIcon: Icon(it.selected),
              label: it.label,
            ),
        ],
      ),
    );
  }
}
