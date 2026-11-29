import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/decks.dart';
import 'screens/progress.dart';
import 'screens/review.dart';
import 'screens/speaking_drill.dart';
import 'screens/today.dart';
import 'theme.dart';

void main() => runApp(const KoeApp());

class KoeApp extends StatelessWidget {
  const KoeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: KoeColor.inkRaised,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: MaterialApp(
        title: 'Koe',
        debugShowCheckedModeBanner: false,
        theme: buildKoeTheme(Brightness.light),
        darkTheme: buildKoeTheme(Brightness.dark),
        themeMode: ThemeMode.dark,
        home: const HomeShell(),
      ),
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

  // Rebuild the selected tab on every switch: these screens read the database
  // in initState, and a stale counter is worse than a lost scroll position.
  Widget _tab(int index) => switch (index) {
        0 => TodayScreen(onOpenTab: _select),
        1 => const SpeakingDrillScreen(),
        2 => const ReviewScreen(),
        3 => const DecksScreen(),
        _ => const ProgressScreen(),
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
              icon: Icon(Icons.refresh_outlined),
              selectedIcon: Icon(Icons.refresh),
              label: 'Review',
            ),
            NavigationDestination(
              icon: Icon(Icons.style_outlined),
              selectedIcon: Icon(Icons.style),
              label: 'Decks',
            ),
            NavigationDestination(
              icon: Icon(Icons.insights_outlined),
              selectedIcon: Icon(Icons.insights),
              label: 'Progress',
            ),
          ],
        ),
      ),
    );
  }
}
