import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/icons.dart';
import '../core/theme.dart';
import '../stores/ops_store.dart';
import 'assistant/assistant_screen.dart';
import 'brain/brain_screen.dart';
import 'home/home_screen.dart';
import 'ops/ops_screen.dart';
import 'work/work_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});
  static AppShellState? of(BuildContext context) => context.findAncestorStateOfType<AppShellState>();

  @override
  State<AppShell> createState() => AppShellState();
}

class AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int index = 0;
  final _visited = <int>{0};

  void go(int i) {
    if (i != index) HapticFeedback.selectionClick();
    setState(() {
      index = i;
      _visited.add(i);
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final ops = context.read<OpsStore>();
    if (state == AppLifecycleState.resumed) {
      ops.resume();
    } else if (state == AppLifecycleState.paused) {
      ops.pause();
    }
  }

  static const _items = [
    (Ic.today, Ic.todayFill, 'Today'),
    (Ic.work, Ic.workFill, 'Work'),
    (Ic.assistant, Ic.assistantFill, 'Assistant'),
    (Ic.pc, Ic.pcFill, 'PC'),
    (Ic.vault, Ic.vaultFill, 'Vault'),
  ];

  @override
  Widget build(BuildContext context) {
    const pages = <Widget>[HomeScreen(), WorkScreen(), AssistantScreen(), OpsScreen(), BrainScreen()];
    return PopScope(
      canPop: index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) go(0);
      },
      child: Scaffold(
        body: IndexedStack(
          index: index,
          children: [
            for (var i = 0; i < pages.length; i++) _visited.contains(i) ? pages[i] : const SizedBox.shrink(),
          ],
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: SafeArea(
            top: false,
            child: SizedBox(
              height: 62,
              child: Row(
                children: [
                  for (var i = 0; i < _items.length; i++)
                    Expanded(
                      child: _NavItem(
                        icon: _items[i].$1,
                        selectedIcon: _items[i].$2,
                        label: _items[i].$3,
                        selected: index == i,
                        onTap: () => go(i),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _NavItem({required this.icon, required this.selectedIcon, required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = selected ? AppColors.ink : AppColors.faint;
    return InkResponse(
      onTap: onTap,
      radius: 36,
      highlightShape: BoxShape.circle,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            transitionBuilder: (child, a) => ScaleTransition(scale: Tween(begin: 0.85, end: 1.0).animate(a), child: child),
            child: Icon(selected ? selectedIcon : icon, key: ValueKey(selected), size: 24, color: c),
          ),
          const SizedBox(height: 4),
          Text(label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? AppColors.text : AppColors.muted,
              )),
        ],
      ),
    );
  }
}
