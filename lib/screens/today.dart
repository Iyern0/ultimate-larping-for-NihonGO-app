import 'package:flutter/material.dart';

import '../data/database.dart';
import '../models.dart';
import '../theme.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';
import '../widgets.dart';
import 'grammar_drill.dart';
import 'kana_gate.dart';
import 'naturalness_drill.dart';
import 'retell_screen.dart';
import 'vocab_drill.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key, this.onOpenTab});

  /// Lets Today send the owner to a tab instead of pushing a duplicate screen.
  final ValueChanged<int>? onOpenTab;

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
    // Speaking and Review are tabs. Pushing them from here was the duplicate
    // door the UI overhaul removed.
    if (block.kind == BlockKind.speaking) {
      widget.onOpenTab?.call(1);
      return;
    }
    if (block.kind == BlockKind.review) {
      widget.onOpenTab?.call(2);
      return;
    }

    final Widget Function(int sessionId)? builder = switch (block.kind) {
      BlockKind.kana => (id) => KanaGateScreen(sessionId: id),
      BlockKind.vocab => (id) => VocabDrillScreen(sessionId: id),
      BlockKind.naturalness => (id) => NaturalnessDrillScreen(sessionId: id),
      BlockKind.grammar => (id) => GrammarDrillScreen(sessionId: id),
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
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final weekday = _weekdays[now.weekday - 1];

    if (_loading) {
      return KoePage(
        eyebrow: 'TODAY',
        purpose: 'Reading your plan.',
        child: const Padding(
          padding: EdgeInsets.only(top: KoeSpace.s32),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
    }

    if (_error != null) {
      return KoePage(
        eyebrow: 'TODAY',
        purpose: 'Your plan could not be read.',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Something went wrong while loading your data.',
              style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: KoeSpace.s12),
            TextButton(
              onPressed: () {
                setState(() {
                  _loading = true;
                  _error = null;
                });
                _load();
              },
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    return KoePage(
      eyebrow: '${weekday.toUpperCase()} · DAY ${_dayIndex + 1}',
      purpose: '${_plan.blocks.length} blocks · ${_plan.totalMinutes} min · '
          'shortest first, ends with speaking',
      primary: 'Start session',
      onPrimary: () => _openBlock(_plan.first),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StatusStrip(
            streak: _streak,
            seen: _kanaSeen,
            solid: _kanaSolid,
            total: _kanaTotal,
            wordSeen: _wordSeen,
            wordSolid: _wordSolid,
            wordTotal: _wordTotal,
          ),
          const SizedBox(height: KoeSpace.s24),
          SectionLabel(
            'Today, in order',
            trailing: Text(
              '${_plan.blocks.length} blocks',
              style: KoeType.number.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: KoeSpace.s8),
          for (var i = 0; i < _plan.blocks.length; i++) ...[
            BlockCard(
              position: i + 1,
              block: _plan.blocks[i],
              onTap: () => _openBlock(_plan.blocks[i]),
            ),
            if (i < _plan.blocks.length - 1) const SizedBox(height: KoeSpace.s8),
          ],
          const SizedBox(height: KoeSpace.s16),
          Text(
            'One session, then stop. A second one today is how streaks turn '
            'into quits.',
            style: KoeType.body.copyWith(
              fontSize: 11,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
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
                        style: KoeType.title.copyWith(fontSize: 14),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Missing a day is allowed. Coming back is the skill.',
                        style: KoeType.body.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _CoverageRow(
              label: 'HIRAGANA',
              seen: seen,
              solid: solid,
              total: total,
            ),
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
              style: KoeType.label(scheme.onSurfaceVariant),
            ),
            const Spacer(),
            Text(
              '$seen / $total',
              style: KoeType.number.copyWith(color: scheme.onSurface),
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
