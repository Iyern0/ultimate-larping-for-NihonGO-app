import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/dictionary_db.dart';
import '../theme.dart';
import '../ui/page.dart';
import '../ui/review_heatmap.dart';
import '../ui/tokens.dart';
import 'anki_study.dart';
import 'dictionary_screen.dart';
import 'kana_lab.dart';

/// Polished Daily Hub (`Today`): surfaces due Anki decks, quick speaking and
/// grammar launches, anytime Kana Lab status, and JLPT Kanji coverage.
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key, this.onOpenTab});

  final ValueChanged<int>? onOpenTab;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  static const _weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  bool _loading = true;
  String? _error;
  int _dayIndex = 0;
  int _streak = 0;

  // Anki due summary
  int _deckCount = 0;
  int _totalDue = 0;
  int _totalFresh = 0;
  int? _firstDeckId;
  String? _firstDeckName;

  // Kana & JLPT Kanji summaries
  int _kanaMastered = 0;
  int _kanaTotal = 92;
  int _n5Learned = 0;
  int _n5Total = 79;
  int _totalKanjiLearned = 0;
  Map<String, int> _heatmapCounts = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final db = AppDatabase.instance;
      final day = await db.dayIndex();
      final streak = await db.streakDays();
      final decks = await db.deckSummaries();
      final kana = await db.totalKanaMastery();
      final learnedKanji = await db.learnedKanji();
      final heatmapCounts = await db.dailyReviewCounts(days: 84);

      var totalDue = 0;
      var totalFresh = 0;
      int? firstId;
      String? firstName;
      for (final d in decks) {
        totalDue += d.due;
        totalFresh += d.fresh;
        if (firstId == null && (d.due > 0 || d.fresh > 0)) {
          firstId = d.id;
          firstName = d.name;
        }
      }
      if (firstId == null && decks.isNotEmpty) {
        firstId = decks.first.id;
        firstName = decks.first.name;
      }

      var n5Total = 79;
      var n5Learned = 0;
      try {
        final dict = DictionaryDatabase.instance;
        final counts = await dict.jlptCounts();
        n5Total = counts[5] ?? 79;
        final n5Chars = await dict.kanjiByJlpt(5);
        for (final k in n5Chars) {
          if (learnedKanji.containsKey(k.char)) n5Learned++;
        }
      } catch (_) {
        // Offline dictionary asset may not be loaded in bare unit tests.
      }

      if (!mounted) return;
      setState(() {
        _dayIndex = day;
        _streak = streak;
        _deckCount = decks.length;
        _totalDue = totalDue;
        _totalFresh = totalFresh;
        _firstDeckId = firstId;
        _firstDeckName = firstName;
        _kanaMastered = kana.mastered;
        _kanaTotal = kana.total;
        _n5Learned = n5Learned;
        _n5Total = n5Total;
        _totalKanjiLearned = learnedKanji.length;
        _heatmapCounts = heatmapCounts;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _openFirstDeckOrDecks() async {
    if (_firstDeckId != null && _firstDeckName != null) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => AnkiStudyScreen(
            deckId: _firstDeckId!,
            deckName: _firstDeckName!,
          ),
        ),
      );
      if (mounted) _load();
      return;
    }
    widget.onOpenTab?.call(3);
  }

  Future<void> _openKanaLab() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const KanaLabScreen()),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final weekday = _weekdays[DateTime.now().weekday - 1];

    final headerActions = [
      IconButton(
        tooltip: 'Offline dictionary',
        onPressed: () {
          Navigator.of(context).push<void>(
            MaterialPageRoute(builder: (_) => const DictionaryScreen()),
          );
        },
        icon: const Icon(Icons.search_rounded),
      ),
      IconButton(
        tooltip: isDark ? 'Switch to light theme' : 'Switch to dark theme',
        onPressed: toggleThemeMode,
        icon: Icon(
          isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
        ),
      ),
    ];

    if (_loading) {
      return KoePage(
        eyebrow: 'TODAY',
        purpose: 'Loading your daily hub.',
        actions: headerActions,
        child: const Padding(
          padding: EdgeInsets.only(top: KoeSpace.s32),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
    }

    if (_error != null) {
      return KoePage(
        eyebrow: 'TODAY',
        purpose: 'Your daily hub could not load.',
        actions: headerActions,
        primary: 'Retry',
        onPrimary: () {
          setState(() {
            _loading = true;
            _error = null;
          });
          _load();
        },
        child: Text(
          _error!,
          style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
        ),
      );
    }

    final kanaDone = _kanaTotal > 0 && _kanaMastered >= _kanaTotal;
    final waitingCards = _totalDue + _totalFresh;
    final n5Pct = _n5Total == 0 ? 0.0 : (_n5Learned / _n5Total).clamp(0.0, 1.0);

    return KoePage(
      eyebrow: '${weekday.toUpperCase()} · DAY ${_dayIndex + 1}',
      purpose: 'Speak out loud, review your decks, and build real sentences.',
      actions: headerActions,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Streak & quick summary strip
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: KoeSpace.s8,
            runSpacing: KoeSpace.s8,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: KoeSpace.s12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(KoeRadius.chip),
                  border: Border.all(
                    color: scheme.primary.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.local_fire_department_rounded,
                      size: 16,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        _streak == 0
                            ? 'Start streak today'
                            : '$_streak ${_streak == 1 ? 'day' : 'days'} streak',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KoeType.number.copyWith(color: scheme.primary),
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '$_totalKanjiLearned kanji learned',
                style: KoeType.number.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: KoeSpace.s16),

          // Hero Anki Card
          Container(
            padding: const EdgeInsets.all(KoeSpace.s24),
            decoration: koeSurface(
              scheme.surfaceContainerLow,
              scheme.primary.withValues(alpha: 0.45),
              radius: KoeRadius.card,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'ANKI VOCABULARY',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KoeType.label(scheme.primary),
                      ),
                    ),
                    if (_deckCount > 0) ...[
                      const SizedBox(width: KoeSpace.s8),
                      Text(
                        '$_deckCount ${_deckCount == 1 ? 'deck' : 'decks'}',
                        style: KoeType.number.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: KoeSpace.s8),
                Text(
                  _deckCount == 0
                      ? 'Import an .apkg deck'
                      : waitingCards == 0
                          ? 'All caught up today'
                          : '$waitingCards cards ready',
                  style: KoeType.title.copyWith(fontSize: 24),
                ),
                const SizedBox(height: KoeSpace.s4),
                Text(
                  _deckCount == 0
                      ? 'Bring your favorite Anki deck — audio plays automatically on reveal.'
                      : '$_totalDue due · $_totalFresh new · ${_firstDeckName ?? ''}',
                  style: KoeType.body.copyWith(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: KoeSpace.s16),
                FilledButton.icon(
                  onPressed: _openFirstDeckOrDecks,
                  icon: Icon(
                    _deckCount == 0
                        ? Icons.file_upload_outlined
                        : Icons.play_arrow_rounded,
                  ),
                  label: Text(
                    _deckCount == 0
                        ? 'Import .apkg deck'
                        : 'Study ${_firstDeckName ?? 'deck'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: KoeSpace.s12),

          // Speak & Grammar quick action grid
          Row(
            children: [
              Expanded(
                child: _QuickTile(
                  icon: Icons.graphic_eq_rounded,
                  title: 'Speak Out Loud',
                  subtitle: 'Furigana + Romaji + Retell',
                  onTap: () => widget.onOpenTab?.call(1),
                ),
              ),
              const SizedBox(width: KoeSpace.s12),
              Expanded(
                child: _QuickTile(
                  icon: Icons.construction_rounded,
                  title: 'Sentence Builder',
                  subtitle: '50 N5–N1 patterns',
                  onTap: () => widget.onOpenTab?.call(2),
                ),
              ),
            ],
          ),
          const SizedBox(height: KoeSpace.s12),

          ReviewHeatmapCard(dailyCounts: _heatmapCounts),
          const SizedBox(height: KoeSpace.s12),

          // Anytime Kana Lab card (compact when mastered)
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(KoeRadius.field),
              side: BorderSide(color: scheme.outline),
            ),
            child: InkWell(
              onTap: _openKanaLab,
              borderRadius: BorderRadius.circular(KoeRadius.field),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: KoeSpace.s16,
                  vertical: kanaDone ? KoeSpace.s12 : KoeSpace.s16,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'あ',
                        style: KoeType.title.copyWith(
                          fontSize: 20,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: KoeSpace.s12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            kanaDone
                                ? 'Kana Lab · All 92 mastered'
                                : 'Kana Lab · Draw & Quiz',
                            style: theme.textTheme.titleMedium,
                          ),
                          if (!kanaDone)
                            Text(
                              '$_kanaMastered / $_kanaTotal Hiragana & Katakana',
                              style: KoeType.body.copyWith(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: KoeSpace.s12),

          // JLPT Kanji mini strip
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(KoeRadius.field),
              side: BorderSide(color: scheme.outline),
            ),
            child: InkWell(
              onTap: () => widget.onOpenTab?.call(4),
              borderRadius: BorderRadius.circular(KoeRadius.field),
              child: Padding(
                padding: const EdgeInsets.all(KoeSpace.s16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'JLPT N5 KANJI',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: KoeType.label(scheme.primary),
                          ),
                        ),
                        const SizedBox(width: KoeSpace.s8),
                        Text(
                          '$_n5Learned / $_n5Total',
                          style: KoeType.number,
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: scheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                    const SizedBox(height: KoeSpace.s8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: n5Pct,
                        minHeight: 6,
                        backgroundColor: scheme.surfaceContainerHighest,
                        valueColor: AlwaysStoppedAnimation(scheme.primary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickTile extends StatelessWidget {
  const _QuickTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KoeRadius.field),
        side: BorderSide(color: scheme.outline),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(KoeRadius.field),
        child: Padding(
          padding: const EdgeInsets.all(KoeSpace.s16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: scheme.primary),
              ),
              const SizedBox(height: KoeSpace.s12),
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: KoeType.body.copyWith(
                  fontSize: 12,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
