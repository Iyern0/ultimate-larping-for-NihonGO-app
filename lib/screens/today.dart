import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/database.dart';
import '../data/dictionary_db.dart';
import '../theme.dart';
import '../ui/koe_craft.dart';
import '../ui/page.dart';
import '../ui/review_heatmap.dart';
import '../ui/settings_sheet.dart';
import '../ui/tokens.dart';
import 'anki_study.dart';
import 'dictionary_screen.dart';
import 'kana_lab.dart';
import 'speaking_drill.dart';

/// Daily Studio Hub (`Today`): surfaces due Anki decks, quick speaking and
/// grammar launches, anytime Kana Lab status, review cadence heatmap, and
/// JLPT Kanji coverage.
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
    HapticFeedback.selectionClick();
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
    widget.onOpenTab?.call(2);
  }

  Future<void> _openKanaLab() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const KanaLabScreen()),
    );
    if (mounted) _load();
  }

  String _greetingForHour(int hour) {
    if (hour < 12) return 'おはよう';
    if (hour < 18) return 'こんにちは';
    return 'こんばんは';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final now = DateTime.now();
    final weekday = _weekdays[now.weekday - 1];
    final vermilion = KoeColor.vermilion(brightness);
    final gold = KoeColor.gold(brightness);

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
        onPressed: () {
          HapticFeedback.selectionClick();
          toggleThemeMode();
        },
        icon: Icon(
          isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
        ),
      ),
      IconButton(
        tooltip: 'Study settings',
        onPressed: () async {
          HapticFeedback.selectionClick();
          await showKoeSettingsSheet(context);
          if (mounted) _load();
        },
        icon: const Icon(Icons.tune_rounded),
      ),
    ];

    if (_loading) {
      return KoePage(
        eyebrow: 'TODAY',
        jpMark: '声',
        purpose: 'Loading your daily studio.',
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
        jpMark: '声',
        purpose: 'Your daily studio could not load.',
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
    final n5Pct =
        _n5Total == 0 ? 0.0 : (_n5Learned / _n5Total).clamp(0.0, 1.0);
    final greeting = _greetingForHour(now.hour);

    return KoePage(
      eyebrow: '${weekday.toUpperCase()} · DAY ${_dayIndex + 1}',
      jpMark: '声',
      purpose: 'Speak out loud, review your decks, and build real sentences.',
      actions: headerActions,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Greeting, Vermilion Hanko streak badge, and kanji counter
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: KoeSpace.s8,
            runSpacing: KoeSpace.s8,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: koeSurface(
                  scheme.surfaceContainerLow,
                  scheme.outline,
                  radius: KoeRadius.chip,
                ),
                child: Text(
                  greeting,
                  style: KoeType.number.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: vermilion.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(KoeRadius.chip),
                  border: Border.all(
                    color: vermilion.withValues(alpha: 0.48),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.local_fire_department_rounded,
                      size: 15,
                      color: vermilion,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _streak == 0
                          ? 'Start streak'
                          : '$_streak ${_streak == 1 ? 'day' : 'days'} streak',
                      style: KoeType.number.copyWith(color: vermilion),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: koeSurface(
                  scheme.surfaceContainerLow,
                  scheme.outline,
                  radius: KoeRadius.chip,
                ),
                child: Text(
                  '$_totalKanjiLearned kanji',
                  style: KoeType.number.copyWith(color: scheme.primary),
                ),
              ),
            ],
          ),
          const SizedBox(height: KoeSpace.s16),

          // Hero Anki Card with atmospheric gradient and subtle seal watermark
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: koeHeroSurface(brightness, scheme),
            child: Stack(
              children: [
                Positioned(
                  right: -6,
                  top: -12,
                  child: IgnorePointer(
                    child: Text(
                      '声',
                      style: TextStyle(
                        fontSize: 96,
                        fontWeight: FontWeight.w700,
                        height: 1.0,
                        color: scheme.primary.withValues(
                          alpha: isDark ? 0.08 : 0.06,
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(KoeSpace.s24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: koeSurface(
                                scheme.primary.withValues(alpha: 0.14),
                                scheme.primary.withValues(alpha: 0.42),
                                radius: KoeRadius.chip,
                              ),
                              child: Text(
                                'ANKI VOCABULARY',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: KoeType.label(scheme.primary),
                              ),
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
                      const SizedBox(height: KoeSpace.s12),
                      Text(
                        _deckCount == 0
                            ? 'Import an .apkg deck'
                            : waitingCards == 0
                                ? 'All caught up today'
                                : '$waitingCards cards ready',
                        style: KoeType.hero.copyWith(
                          fontSize: 27,
                          color: scheme.onSurface,
                        ),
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
              ],
            ),
          ),
          const SizedBox(height: KoeSpace.s12),

          // Speak & Grammar quick action grid with distinct personalities
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _QuickTile(
                  icon: Icons.graphic_eq_rounded,
                  accent: scheme.primary,
                  title: 'Speak Out Loud',
                  subtitle: 'Furigana · Romaji · 60s',
                  trailingBadge: KoeVoiceWave(
                    active: false,
                    color: scheme.primary,
                    bars: 4,
                    height: 14,
                  ),
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => const SpeakingDrillScreen(),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: KoeSpace.s12),
              Expanded(
                child: _QuickTile(
                  icon: Icons.forum_rounded,
                  accent: gold,
                  title: 'Sentence Builder',
                  subtitle: 'Chat Roleplay & N5–N1',
                  onTap: () => widget.onOpenTab?.call(1),
                ),
              ),
            ],
          ),
          const SizedBox(height: KoeSpace.s12),

          ReviewHeatmapCard(dailyCounts: _heatmapCounts),
          const SizedBox(height: KoeSpace.s12),

          // Anytime Kana Lab card
          KoePressable(
            onTap: _openKanaLab,
            borderRadius: BorderRadius.circular(KoeRadius.field),
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: KoeSpace.s16,
                vertical: kanaDone ? KoeSpace.s12 : KoeSpace.s16,
              ),
              decoration: koeElevatedSurface(
                brightness,
                scheme.surfaceContainerLow,
                scheme.outline,
                radius: KoeRadius.field,
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: scheme.primary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      'あ',
                      style: KoeType.title.copyWith(
                        fontSize: 21,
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
                  if (kanaDone) ...[
                    KoeHankoStamp(
                      glyph: '済',
                      color: KoeColor.success(brightness),
                      size: 24,
                    ),
                    const SizedBox(width: KoeSpace.s8),
                  ],
                  Icon(
                    Icons.chevron_right_rounded,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: KoeSpace.s12),

          // JLPT N5 Kanji progress strip -> opens Progress tab (index 3)
          KoePressable(
            onTap: () => widget.onOpenTab?.call(3),
            borderRadius: BorderRadius.circular(KoeRadius.field),
            child: Container(
              padding: const EdgeInsets.all(KoeSpace.s16),
              decoration: koeElevatedSurface(
                brightness,
                scheme.surfaceContainerLow,
                scheme.outline,
                radius: KoeRadius.field,
              ),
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
                        style: KoeType.number.copyWith(color: scheme.onSurface),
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
                  KoeProgressBar(
                    value: n5Pct,
                    height: 7,
                  ),
                ],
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
    required this.accent,
    required this.title,
    required this.subtitle,
    this.trailingBadge,
    required this.onTap,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;
  final Widget? trailingBadge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    return KoePressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(KoeRadius.field),
      child: Container(
        padding: const EdgeInsets.all(KoeSpace.s16),
        decoration: koeElevatedSurface(
          brightness,
          scheme.surfaceContainerLow,
          scheme.outline,
          radius: KoeRadius.field,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 18, color: accent),
                ),
                const Spacer(),
                ?trailingBadge,
              ],
            ),
            const SizedBox(height: KoeSpace.s12),
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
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
    );
  }
}
