import 'package:flutter/material.dart';

import '../ui/koe_craft.dart';
import 'kana_lab.dart';
import 'kanji_progress.dart';

/// Unified Progress tab combining JLPT N5–N1 Kanji coverage and the anytime
/// Kana Lab (draw + quiz + chart).
class ProgressHubScreen extends StatefulWidget {
  const ProgressHubScreen({super.key, this.initialSubTab = 0});

  final int initialSubTab;

  @override
  State<ProgressHubScreen> createState() => _ProgressHubScreenState();
}

class _ProgressHubScreenState extends State<ProgressHubScreen> {
  late int _subTab = widget.initialSubTab;

  @override
  Widget build(BuildContext context) {
    final switcher = KoeSoftTabs(
      labels: const ['JLPT Kanji', 'Kana Lab'],
      index: _subTab,
      onChanged: (i) => setState(() => _subTab = i),
    );

    if (_subTab == 0) {
      return KanjiProgressScreen(topBanner: switcher);
    }
    return KanaLabScreen(topBanner: switcher, embedded: true);
  }
}
