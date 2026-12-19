import 'package:flutter/material.dart';

import '../ui/koe_craft.dart';
import 'decks.dart';
import 'dictionary_screen.dart';
import 'words.dart';

/// Unified Vocabulary tab combining imported `.apkg` Anki decks (`My Decks`)
/// and the offline JLPT `Word Bank`, plus quick Dictionary lookup.
class VocabHubScreen extends StatefulWidget {
  const VocabHubScreen({super.key, this.initialSubTab = 0});

  final int initialSubTab;

  @override
  State<VocabHubScreen> createState() => _VocabHubScreenState();
}

class _VocabHubScreenState extends State<VocabHubScreen> {
  late int _subTab = widget.initialSubTab;

  @override
  Widget build(BuildContext context) {
    final switcher = KoeSoftTabs(
      labels: const ['My Decks', 'Word Bank'],
      index: _subTab,
      onChanged: (i) => setState(() => _subTab = i),
    );

    if (_subTab == 0) {
      return DecksScreen(
        topBanner: switcher,
        headerActions: [
          IconButton(
            tooltip: 'Offline dictionary',
            onPressed: () {
              Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => const DictionaryScreen()),
              );
            },
            icon: const Icon(Icons.search_rounded),
          ),
        ],
      );
    }

    return WordsScreen(topBanner: switcher);
  }
}
