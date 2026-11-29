import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/grammar.dart';
import '../data/kana.dart';
import '../data/naturalness.dart';
import '../data/vocabulary.dart';
import '../theme.dart';

/// Proof of work, not a motivational dashboard. Every number here is a count of
/// something you produced, and every one of them can go down if you skip.
class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key});

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  bool _loading = true;
  int _streak = 0;
  int _sessions = 0;
  ({int seen, int solid, int total}) _kana =
      (seen: 0, solid: 0, total: 0);
  ({int seen, int solid, int total}) _words =
      (seen: 0, solid: 0, total: 0);
  ({int seen, int solid, int total}) _natural =
      (seen: 0, solid: 0, total: 0);
  ({int seen, int solid, int total}) _grammar =
      (seen: 0, solid: 0, total: 0);
  int _openErrors = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = AppDatabase.instance;
    final streak = await db.streakDays();
    final sessions = await db.totalSessions();
    final kana = await db.kanaProgress('hiragana');
    final words = await db.vocabProgress();
    final natural = await db.drillProgress('naturalness_state');
    final grammar = await db.drillProgress('grammar_state');
    final errors = await db.errorStats();
    if (!mounted) return;
    setState(() {
      _streak = streak;
      _sessions = sessions;
      _kana = kana;
      _words = words;
      _natural = natural;
      _grammar = grammar;
      _openErrors = errors.open;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (_loading) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 96),
        children: [
          Text('PROGRESS',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
                color: scheme.onSurfaceVariant,
              )),
          const SizedBox(height: 10),
          Text('$_sessions session${_sessions == 1 ? '' : 's'}',
              style: theme.textTheme.displaySmall),
          const SizedBox(height: 6),
          Text(
            '$_streak day${_streak == 1 ? '' : 's'} in a row · every number '
            'below counts something you produced out loud.',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant, height: 1.5),
          ),
          const SizedBox(height: 24),
          _CoverageCard(
            label: 'KANA',
            seen: _kana.seen,
            solid: _kana.solid,
            total: _kana.total == 0 ? (kanaByScript['hiragana']?.length ?? 46) : _kana.total,
            note: 'solid = answered right twice in a row',
          ),
          _CoverageCard(
            label: 'WORDS',
            seen: _words.seen,
            solid: _words.solid,
            total: _words.total == 0 ? coreWords.length : _words.total,
            note: 'spoken before revealed',
          ),
          _CoverageCard(
            label: 'NATURALNESS',
            seen: _natural.seen,
            solid: _natural.solid,
            total: _natural.total == 0 ? naturalnessCards.length : _natural.total,
            note: 'rehearsed out loud, target visible',
          ),
          _CoverageCard(
            label: 'GRAMMAR',
            seen: _grammar.seen,
            solid: _grammar.solid,
            total: _grammar.total == 0 ? grammarPatterns.length : _grammar.total,
            note: 'three own sentences per pattern',
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(Icons.history_edu,
                    size: 20, color: KoeColor.vermilion),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$_openErrors in the error ledger',
                          style: theme.textTheme.titleSmall),
                      const SizedBox(height: 3),
                      Text(
                        _openErrors == 0
                            ? 'Nothing filed. That means either accuracy or '
                                'not listening — you know which.'
                            : 'Each one leaves after you say it right.',
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          Text(
            'What this app will not do',
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          Text(
            'It will not tell you that a Japanese person would find you '
            'charming. It cannot hear pitch accent. It has no idea whether your '
            'particles are idiomatic. Those need a human — one conversation a '
            'week with a real speaker does more for that than any app.',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant, height: 1.6),
          ),
        ],
      ),
    );
  }
}

class _CoverageCard extends StatelessWidget {
  const _CoverageCard({
    required this.label,
    required this.seen,
    required this.solid,
    required this.total,
    required this.note,
  });

  final String label;
  final int seen;
  final int solid;
  final int total;
  final String note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final value = total == 0 ? 0.0 : (seen / total).clamp(0.0, 1.0);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                  color: KoeColor.matcha,
                ),
              ),
              const Spacer(),
              Text(
                '$seen / $total',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: value,
              minHeight: 4,
              backgroundColor: scheme.surfaceContainerHighest,
              valueColor: const AlwaysStoppedAnimation(KoeColor.matcha),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '$solid solid · $note',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
