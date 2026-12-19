import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/dictionary_db.dart';
import '../theme.dart';
import '../ui/koe_craft.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';
import '../ui/word_detail_sheet.dart';
import '../widgets.dart';

/// JLPT N5–N1 Kanji Progress tracker using hybrid tracking + lazy SliverGrid
/// rendering so N1 (1,401 kanji) scrolls smoothly without UI freezes.
class KanjiProgressScreen extends StatefulWidget {
  const KanjiProgressScreen({super.key, this.topBanner});

  final Widget? topBanner;

  @override
  State<KanjiProgressScreen> createState() => _KanjiProgressScreenState();
}

class _KanjiProgressScreenState extends State<KanjiProgressScreen> {
  bool _loading = true;
  String? _error;
  int _selectedLevel = 5; // N5 first
  Map<String, String> _learned = const {};
  Map<int, List<DictKanji>> _byLevel = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final learned = await AppDatabase.instance.learnedKanji();
      final dict = DictionaryDatabase.instance;
      final levels = <int, List<DictKanji>>{};
      for (final lvl in const [5, 4, 3, 2, 1]) {
        levels[lvl] = await dict.kanjiByJlpt(lvl);
      }
      if (!mounted) return;
      setState(() {
        _learned = learned;
        _byLevel = levels;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load JLPT kanji data: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final soft = KoeColor.softHighlight(brightness);
    final vermilion = KoeColor.vermilion(brightness);

    if (_loading) {
      return KoePage(
        eyebrow: 'JLPT KANJI',
        jpMark: '漢',
        topBanner: widget.topBanner,
        purpose: 'Loading N5–N1 kanji coverage.',
        child: const Padding(
          padding: EdgeInsets.only(top: KoeSpace.s32),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
    }

    if (_error != null) {
      return KoePage(
        eyebrow: 'JLPT KANJI',
        jpMark: '漢',
        topBanner: widget.topBanner,
        purpose: 'Could not read JLPT kanji.',
        primary: 'Retry',
        onPrimary: () {
          setState(() {
            _loading = true;
            _error = null;
          });
          _load();
        },
        child: EmptyNote(
          icon: Icons.error_outline,
          title: 'Dictionary database unavailable',
          body: _error!,
        ),
      );
    }

    final totalLearned = _learned.length;
    final ankiCount =
        _learned.values.where((source) => source == 'anki_easy').length;
    final currentList = _byLevel[_selectedLevel] ?? const <DictKanji>[];
    var currentLearned = 0;
    for (final k in currentList) {
      if (_learned.containsKey(k.char)) currentLearned++;
    }
    final activePct = currentList.isEmpty
        ? 0.0
        : (currentLearned / currentList.length).clamp(0.0, 1.0);
    final pctInt = (activePct * 100).round();

    return KoePage(
      eyebrow: 'JLPT KANJI · $totalLearned LEARNED',
      jpMark: '漢',
      topBanner: widget.topBanner,
      scroll: false,
      purpose:
          'Tap any kanji to inspect or mark it. Anki "Easy" cards let you pick kanji.',
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Horizontal N5–N1 ribbon
                Row(
                  children: [
                    for (var i = 0; i < 5; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: _LevelRibbonTile(
                          level: 5 - i,
                          items: _byLevel[5 - i] ?? const [],
                          learned: _learned,
                          selected: _selectedLevel == (5 - i),
                          onTap: () => setState(() => _selectedLevel = 5 - i),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: KoeSpace.s12),

                // Soft hero summary for active JLPT level
                Container(
                  padding: const EdgeInsets.all(KoeSpace.s16),
                  decoration: koeHeroSurface(brightness, scheme),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'JLPT N$_selectedLevel',
                            style: KoeType.pageTitle.copyWith(fontSize: 21),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: koeSurface(
                              scheme.primary.withValues(alpha: 0.14),
                              Colors.transparent,
                              radius: KoeRadius.chip,
                            ),
                            child: Text(
                              '$pctInt%',
                              style: KoeType.number.copyWith(
                                color: scheme.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: KoeSpace.s8),
                      KoeProgressBar(value: activePct, height: 7),
                      const SizedBox(height: KoeSpace.s8),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: KoeSpace.s8,
                        runSpacing: 4,
                        children: [
                          Text(
                            '$currentLearned / ${currentList.length} kanji known',
                            style: KoeType.number.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          if (ankiCount > 0)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: vermilion,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  '$ankiCount from Anki',
                                  style: KoeType.number.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: KoeSpace.s16),

                SectionLabel(
                  'N$_selectedLevel Kanji (${currentList.length})',
                  trailing: Flexible(
                    child: Text(
                      'Tap to inspect',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KoeType.body.copyWith(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 6,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              childAspectRatio: 1,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, i) {
                final k = currentList[i];
                final source = _learned[k.char];
                final isKnown = source != null;
                final isAuto = source == 'anki_easy';

                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => showWordDetailSheet(
                    context,
                    kanjiChar: k.char,
                    onKanjiChanged: _load,
                  ),
                  child: Stack(
                    children: [
                      Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isKnown
                              ? scheme.primary.withValues(alpha: 0.16)
                              : scheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                          border: isKnown
                              ? Border.all(
                                  color: scheme.primary.withValues(alpha: 0.6),
                                )
                              : null,
                        ),
                        child: Text(
                          k.char,
                          style: KoeType.title.copyWith(
                            fontSize: 21,
                            color: isKnown ? soft : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (isAuto)
                        Positioned(
                          top: 4,
                          right: 4,
                          child: Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: vermilion,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
              childCount: currentList.length,
            ),
          ),
        ],
      ),
    );
  }
}

class _LevelRibbonTile extends StatelessWidget {
  const _LevelRibbonTile({
    required this.level,
    required this.items,
    required this.learned,
    required this.selected,
    required this.onTap,
  });

  final int level;
  final List<DictKanji> items;
  final Map<String, String> learned;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final total = items.length;
    var count = 0;
    for (final k in items) {
      if (learned.containsKey(k.char)) count++;
    }
    final pct = total == 0 ? 0.0 : (count / total).clamp(0.0, 1.0);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(KoeRadius.field),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: koeElevatedSurface(
          brightness,
          selected
              ? scheme.primary.withValues(alpha: 0.16)
              : scheme.surfaceContainerLow,
          selected ? scheme.primary : scheme.outline,
          radius: KoeRadius.field,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'N$level',
                maxLines: 1,
                style: KoeType.label(
                  selected ? scheme.primary : scheme.onSurface,
                ),
              ),
            ),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$count/$total',
                maxLines: 1,
                style: KoeType.number.copyWith(
                  fontSize: 10,
                  color: selected ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 5),
            KoeProgressBar(value: pct, height: 3),
          ],
        ),
      ),
    );
  }
}
