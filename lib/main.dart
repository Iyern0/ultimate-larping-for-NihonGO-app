import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'screens/grammar_units.dart';
import 'screens/progress_hub.dart';
import 'screens/today.dart';
import 'screens/vocab_hub.dart';
import 'theme.dart';
import 'ui/tokens.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  loadSavedThemeMode();
  runApp(const KoeApp());
}

class KoeApp extends StatelessWidget {
  const KoeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: koeThemeMode,
      builder: (context, mode, _) {
        final isDark = mode == ThemeMode.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
              .copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor:
                isDark ? KoeColor.oceanBg : KoeColor.mistBg,
            systemNavigationBarIconBrightness:
                isDark ? Brightness.light : Brightness.dark,
          ),
          child: MaterialApp(
            title: 'Koe',
            debugShowCheckedModeBanner: false,
            theme: buildKoeTheme(Brightness.light),
            darkTheme: buildKoeTheme(Brightness.dark),
            themeMode: mode,
            home: const HomeShell(),
          ),
        );
      },
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  void _select(int index) {
    if (index == _index) return;
    HapticFeedback.selectionClick();
    setState(() => _index = index);
  }

  Widget _tab(int index) => switch (index) {
        0 => TodayScreen(onOpenTab: _select),
        1 => const GrammarUnitsScreen(),
        2 => const VocabHubScreen(),
        _ => const ProgressHubScreen(),
      };

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return Scaffold(
      body: AnimatedSwitcher(
        duration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 160),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: KeyedSubtree(
          key: ValueKey<int>(_index),
          child: _tab(_index),
        ),
      ),
      bottomNavigationBar: _KoeBottomBar(
        selectedIndex: _index,
        onSelected: _select,
      ),
    );
  }
}

class _NavItem {
  const _NavItem(this.label, this.icon, this.activeIcon);

  final String label;
  final IconData icon;
  final IconData activeIcon;
}

const _navItems = <_NavItem>[
  _NavItem('Home', Icons.home_outlined, Icons.home_rounded),
  _NavItem('Grammar', Icons.forum_outlined, Icons.forum_rounded),
  _NavItem('Vocab', Icons.style_outlined, Icons.style_rounded),
  _NavItem('Progress', Icons.auto_awesome_outlined, Icons.auto_awesome_rounded),
];

class _KoeBottomBar extends StatelessWidget {
  const _KoeBottomBar({
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          KoeSpace.s16,
          KoeSpace.s4,
          KoeSpace.s16,
          KoeSpace.s12,
        ),
        child: Container(
          height: 68,
          decoration: koeElevatedSurface(
            brightness,
            scheme.surfaceContainerLow,
            scheme.outline,
            radius: 26,
          ),
          child: Row(
            children: [
              for (var i = 0; i < _navItems.length; i++)
                Expanded(
                  child: _KoeNavButton(
                    item: _navItems[i],
                    selected: i == selectedIndex,
                    isDark: isDark,
                    disableAnimations: disableAnimations,
                    onTap: () => onSelected(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KoeNavButton extends StatelessWidget {
  const _KoeNavButton({
    required this.item,
    required this.selected,
    required this.isDark,
    required this.disableAnimations,
    required this.onTap,
  });

  final _NavItem item;
  final bool selected;
  final bool isDark;
  final bool disableAnimations;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final activeColor = scheme.primary;
    final inactiveColor = scheme.onSurfaceVariant;

    return Semantics(
      selected: selected,
      button: true,
      label: item.label,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: disableAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 160),
                curve: Curves.easeOutCubic,
                width: selected ? 48 : 34,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected
                      ? activeColor.withValues(alpha: isDark ? 0.22 : 0.14)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(KoeRadius.chip),
                ),
                child: Icon(
                  selected ? item.activeIcon : item.icon,
                  size: 20,
                  color: selected ? activeColor : inactiveColor,
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  item.label,
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: KoeType.fontDisplay,
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? activeColor : inactiveColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
