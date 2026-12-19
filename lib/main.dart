import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sqflite_common_ffi/sqflite_common_ffi.dart';

import 'screens/decks.dart';
import 'screens/grammar_units.dart';
import 'screens/kanji_progress.dart';
import 'screens/speaking_drill.dart';
import 'screens/today.dart';
import 'screens/words.dart';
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
                isDark ? KoeColor.oceanCard : KoeColor.mistCard,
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
        1 => const SpeakingDrillScreen(),
        2 => const GrammarUnitsScreen(),
        3 => const WordsScreen(),
        4 => const DecksScreen(),
        _ => const KanjiProgressScreen(),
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
  _NavItem('Today', Icons.today_outlined, Icons.today_rounded),
  _NavItem('Speak', Icons.graphic_eq_outlined, Icons.graphic_eq_rounded),
  _NavItem('Grammar', Icons.construction_outlined, Icons.construction_rounded),
  _NavItem('Words', Icons.menu_book_outlined, Icons.menu_book_rounded),
  _NavItem('Decks', Icons.style_outlined, Icons.style_rounded),
  _NavItem('Kanji', Icons.translate_outlined, Icons.translate_rounded),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(
          top: BorderSide(color: scheme.outline, width: 1),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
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
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: disableAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 160),
                curve: Curves.easeOutCubic,
                width: selected ? 44 : 32,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected
                      ? activeColor.withValues(alpha: isDark ? 0.20 : 0.14)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(KoeRadius.chip),
                ),
                child: Icon(
                  selected ? item.activeIcon : item.icon,
                  size: 20,
                  color: selected ? activeColor : inactiveColor,
                ),
              ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  item.label,
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: KoeType.fontSans,
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    letterSpacing: 0.1,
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
