import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/dictionary_db.dart';
import '../theme.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';
import '../ui/word_detail_sheet.dart';
import '../widgets.dart';

/// JLPT N5–N1 Kanji Progress tracker using hybrid tracking:
/// manual tap in the grid/popup + automatic promotion when grading an Anki
/// card `Easy`.
class KanjiProgressScreen extends StatefulWidget {
  const KanjiProgressScreen({super.key});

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

    if (_loading) {
      return const KoePage(
        eyebrow: 'JLPT KANJI',
        purpose: 'Loading N5–N1 kanji coverage.',
        child: Padding(
          padding: EdgeInsets.only(top: KoeSpace.s32),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
    }

    if (_error != null) {
      return KoePage(
        eyebrow: 'JLPT KANJI',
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

    return KoePage(
      eyebrow: 'JLPT KANJI · $totalLearned LEARNED',
      purpose:
          'Tap any kanji to inspect or mark it. Anki "Easy" cards mark kanji automatically.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (ankiCount > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: KoeSpace.s12),
              child: Text(
                '$ankiCount auto-learned from Anki · ${totalLearned - ankiCount} marked manually',
                style: KoeType.number.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),

          // JLPT N5..N1 level cards
          for (final lvl in const [5, 4, 3, 2, 1]) ...[
            _LevelRow(
              level: lvl,
              items: _byLevel[lvl] ?? const [],
              learned: _learned,
              selected: _selectedLevel == lvl,
              onTap: () => setState(() => _selectedLevel = lvl),
            ),
            const SizedBox(height: KoeSpace.s8),
          ],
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

          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 6,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              childAspectRatio: 1,
            ),
            itemCount: currentList.length,
            itemBuilder: (context, i) {
              final k = currentList[i];
              final source = _learned[k.char];
              final isKnown = source != null;
              final isAuto = source == 'anki_easy';

              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => showWordDetailSheet(
                  context,
                  kanjiChar: k.char,
                  onKanjiChanged: _load,
                ),
                child: Stack(
                  children: [
                    Container(
                      alignment: Alignment.center,
                      decoration: koeSurface(
                        isKnown
                            ? scheme.primary.withValues(alpha: 0.18)
                            : scheme.surfaceContainerLow,
                        isKnown ? scheme.primary : scheme.outline,
                        radius: 10,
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
                            color: scheme.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _LevelRow extends StatelessWidget {
  const _LevelRow({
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
    final total = items.length;
    var count = 0;
    for (final k in items) {
      if (learned.containsKey(k.char)) count++;
    }
    final pct = total == 0 ? 0.0 : (count / total).clamp(0.0, 1.0);

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KoeRadius.field),
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outline,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(KoeRadius.field),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: KoeSpace.s16,
            vertical: KoeSpace.s12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'JLPT N$level',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KoeType.label(
                        selected ? scheme.primary : scheme.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: KoeSpace.s8),
                  Text(
                    '$count / $total',
                    style: KoeType.number.copyWith(
                      color: selected ? scheme.primary : scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: KoeSpace.s8),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: pct,
                  minHeight: 5,
                  backgroundColor: scheme.surfaceContainerHighest,
                  valueColor: AlwaysStoppedAnimation(scheme.primary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
