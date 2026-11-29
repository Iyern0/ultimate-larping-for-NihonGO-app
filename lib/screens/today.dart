import 'package:flutter/material.dart';

import '../data/database.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'grammar_drill.dart';
import 'kana_gate.dart';
import 'naturalness_drill.dart';
import 'retell_screen.dart';
import 'speaking_drill.dart';
import 'vocab_drill.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  int _dayIndex = 0;
  int _streak = 0;
  int _kanaSeen = 0;
  int _kanaSolid = 0;
  int _kanaTotal = 46;
  int _wordSeen = 0;
  int _wordSolid = 0;
  int _wordTotal = 0;
  bool _loading = true;
  String? _error;

  static const _weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  SessionPlan get _plan => SessionBuilder.forDay(_dayIndex);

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
      final kana = await db.kanaProgress('hiragana');
      final words = await db.vocabProgress();
      if (!mounted) return;
      setState(() {
        _dayIndex = day;
        _streak = streak;
        _kanaSeen = kana.seen;
        _kanaSolid = kana.solid;
        _kanaTotal = kana.total == 0 ? 46 : kana.total;
        _wordSeen = words.seen;
        _wordSolid = words.solid;
        _wordTotal = words.total == 0 ? 60 : words.total;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _openBlock(SessionBlock block) async {
    final Widget Function(int sessionId)? builder = switch (block.kind) {
      BlockKind.kana => (id) => KanaGateScreen(sessionId: id),
      BlockKind.vocab => (id) => VocabDrillScreen(sessionId: id),
      BlockKind.naturalness => (id) => NaturalnessDrillScreen(sessionId: id),
      BlockKind.grammar => (id) => GrammarDrillScreen(sessionId: id),
      BlockKind.speaking => (id) => SpeakingDrillScreen(sessionId: id),
      BlockKind.retell || BlockKind.input => (id) => RetellScreen(sessionId: id),
      _ => null,
    };
    if (builder == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('${block.kind.label} — not built yet'),
            duration: const Duration(seconds: 2),
          ),
        );
      return;
    }

    final sessionId = await AppDatabase.instance.startSession(
      dayIndex: _dayIndex,
      minutes: _plan.totalMinutes,
    );
    if (!mounted) return;

    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => builder(sessionId)),
    );
    if (!mounted) return;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = DateTime.now();
    final weekday = _weekdays[now.weekday - 1];

    if (_loading) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Database error:\n$_error',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ),
      );
    }

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${weekday.toUpperCase()} · DAY ${_dayIndex + 1}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Text("Today's session", style: theme.textTheme.displaySmall),
                const SizedBox(height: 6),
                Text(
                  '${_plan.blocks.length} blocks · ${_plan.totalMinutes} min · '
                  'ends with speaking',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                _StatusStrip(
                  streak: _streak,
                  seen: _kanaSeen,
                  solid: _kanaSolid,
                  total: _kanaTotal,
                  wordSeen: _wordSeen,
                  wordSolid: _wordSolid,
                  wordTotal: _wordTotal,
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverToBoxAdapter(
            child: SectionLabel(
              'Order matters',
              trailing: Text(
                'shortest first',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontSize: 11,
                ),
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverList.separated(
            itemCount: _plan.blocks.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) => BlockCard(
              position: i + 1,
              block: _plan.blocks[i],
              onTap: () => _openBlock(_plan.blocks[i]),
            ),
          ),
        ),
        const SliverPadding(padding: EdgeInsets.only(bottom: 16)),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          sliver: SliverToBoxAdapter(
            child: Column(
              children: [
                FilledButton(
                  onPressed: () => _openBlock(_plan.first),
                  child: const Text('Start session'),
                ),
                const SizedBox(height: 12),
                Text(
                  'One session, then stop. A second one today is how streaks '
                  'turn into quits.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _StatusStrip extends StatelessWidget {
  const _StatusStrip({
    required this.streak,
    required this.seen,
    required this.solid,
    required this.total,
    required this.wordSeen,
    required this.wordSolid,
    required this.wordTotal,
  });

  final int streak;
  final int seen;
  final int solid;
  final int total;
  final int wordSeen;
  final int wordSolid;
  final int wordTotal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: KoeColor.vermilion.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.local_fire_department_outlined,
                    size: 20,
                    color: KoeColor.vermilion,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        streak == 0
                            ? 'No streak yet'
                            : '$streak ${streak == 1 ? "day" : "days"} in a row',
                        style:
                            theme.textTheme.titleMedium?.copyWith(fontSize: 14),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Missing a day is allowed. Coming back is the skill.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontSize: 11,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _CoverageRow(label: 'HIRAGANA', seen: seen, solid: solid, total: total),
            const SizedBox(height: 8),
            _CoverageRow(
              label: 'WORDS',
              seen: wordSeen,
              solid: wordSolid,
              total: wordTotal,
            ),
          ],
        ),
      ),
    );
  }
}

/// One "how far through this set" row: label, solid count, seen / total, bar.
class _CoverageRow extends StatelessWidget {
  const _CoverageRow({
    required this.label,
    required this.seen,
    required this.solid,
    required this.total,
  });

  final String label;
  final int seen;
  final int solid;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pct = total == 0 ? 0.0 : seen / total;

    return Column(
      children: [
        Row(
          children: [
            Text(
              solid > 0 ? '$label · $solid SOLID' : label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.9,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const Spacer(),
            Text(
              '$seen / $total',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: pct,
            minHeight: 4,
            backgroundColor: scheme.surfaceContainerHighest,
            valueColor: const AlwaysStoppedAnimation(KoeColor.matcha),
          ),
        ),
      ],
    );
  }
}
