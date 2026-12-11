import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/decks.dart';
import 'screens/grammar_units.dart';
import 'screens/kanji_progress.dart';
import 'screens/speaking_drill.dart';
import 'screens/words.dart';
import 'screens/today.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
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
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: _tab(_index),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: scheme.outline, width: 1),
          ),
        ),
        child: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: _select,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.today_outlined),
              selectedIcon: Icon(Icons.today),
              label: 'Today',
            ),
            NavigationDestination(
              icon: Icon(Icons.graphic_eq_outlined),
              selectedIcon: Icon(Icons.graphic_eq),
              label: 'Speak',
            ),
            NavigationDestination(
              icon: Icon(Icons.construction_outlined),
              selectedIcon: Icon(Icons.construction),
              label: 'Grammar',
            ),
            NavigationDestination(
              icon: Icon(Icons.menu_book_outlined),
              selectedIcon: Icon(Icons.menu_book),
              label: 'Words',
            ),
            NavigationDestination(
              icon: Icon(Icons.style_outlined),
              selectedIcon: Icon(Icons.style),
              label: 'Decks',
            ),
            NavigationDestination(
              icon: Icon(Icons.translate_outlined),
              selectedIcon: Icon(Icons.translate),
              label: 'Kanji',
            ),
          ],
        ),
      ),
    );
  }
}
