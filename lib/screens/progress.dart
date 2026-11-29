import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/grammar.dart';
import '../data/kana.dart';
import '../data/naturalness.dart';
import '../data/vocabulary.dart';
import '../theme.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';

/// Proof of work, not a motivational dashboard. Every number here is a count of
/// something you produced, and every one of them can go down if you skip.
class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key});

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  bool _loading = true;
  String? _error;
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
  ({int deckCount, int seen, int solid, int total}) _anki =
      (deckCount: 0, seen: 0, solid: 0, total: 0);
  int _openErrors = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final db = AppDatabase.instance;
      final streak = await db.streakDays();
      final sessions = await db.totalSessions();
      final kana = await db.kanaProgress('hiragana');
      final words = await db.vocabProgress();
      final natural = await db.drillProgress('naturalness_state');
      final grammar = await db.drillProgress('grammar_state');
      final anki = await db.totalAnkiProgress();
      final errors = await db.errorStats();
      if (!mounted) return;
      setState(() {
        _streak = streak;
        _sessions = sessions;
        _kana = kana;
        _words = words;
        _natural = natural;
        _grammar = grammar;
        _anki = anki;
        _openErrors = errors.open;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not read your progress: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (_loading) {
      return const KoePage(
        eyebrow: 'PROGRESS',
        purpose: 'Counting what you have produced.',
        child: Padding(
          padding: EdgeInsets.only(top: KoeSpace.s32),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
    }

    if (_error != null) {
      return KoePage(
        eyebrow: 'PROGRESS',
        purpose: 'Your progress could not be read.',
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

    return KoePage(
      eyebrow: 'PROGRESS',
      purpose: '$_sessions session${_sessions == 1 ? '' : 's'} · '
          '$_streak day${_streak == 1 ? '' : 's'} in a row · read-only',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CoverageCard(
            label: 'KANA',
            seen: _kana.seen,
            solid: _kana.solid,
            total: _kana.total == 0
                ? (kanaByScript['hiragana']?.length ?? 46)
                : _kana.total,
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
          if (_anki.deckCount > 0)
            _CoverageCard(
              label: 'IMPORTED DECKS',
              seen: _anki.seen,
              solid: _anki.solid,
              total: _anki.total,
              note:
                  '${_anki.deckCount} ${_anki.deckCount == 1 ? 'deck' : 'decks'} imported locally',
            ),
          const SizedBox(height: KoeSpace.s4),
          Container(
            padding: const EdgeInsets.all(KoeSpace.s16),
            decoration: koeSurface(
              scheme.surfaceContainerLow,
              scheme.outline,
              radius: KoeRadius.field,
            ),
            child: Row(
              children: [
                const Icon(Icons.history_edu,
                    size: 20, color: KoeColor.vermilion),
                const SizedBox(width: KoeSpace.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$_openErrors in the error ledger',
                          style: theme.textTheme.titleSmall),
                      const SizedBox(height: KoeSpace.s4),
                      Text(
                        _openErrors == 0
                            ? 'Nothing filed. That means either accuracy or '
                                'not listening — you know which.'
                            : 'Each one leaves after you say it right.',
                        style: KoeType.body.copyWith(
                          fontSize: 13,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: KoeSpace.s24),
          Text(
            'What this app will not do',
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: KoeSpace.s8),
          Text(
            'It will not tell you that a Japanese person would find you '
            'charming. It cannot hear pitch accent. It has no idea whether your '
            'particles are idiomatic. Those need a human — one conversation a '
            'week with a real speaker does more for that than any app.',
            style: KoeType.body.copyWith(
              fontSize: 13,
              color: scheme.onSurfaceVariant,
              height: 1.6,
            ),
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
    final scheme = Theme.of(context).colorScheme;
    final value = total == 0 ? 0.0 : (seen / total).clamp(0.0, 1.0);

    return Container(
      margin: const EdgeInsets.only(bottom: KoeSpace.s12),
      padding: const EdgeInsets.all(KoeSpace.s16),
      decoration: koeSurface(
        scheme.surfaceContainerLow,
        scheme.outline,
        radius: KoeRadius.field,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(label, style: KoeType.label(KoeColor.matcha)),
              const Spacer(),
              Text(
                '$seen / $total',
                style: KoeType.number.copyWith(
                  fontSize: 13,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: KoeSpace.s8),
          ClipRRect(
            borderRadius: BorderRadius.circular(KoeRadius.chip),
            child: LinearProgressIndicator(
              value: value,
              minHeight: 4,
              backgroundColor: scheme.surfaceContainerHighest,
              valueColor: const AlwaysStoppedAnimation(KoeColor.matcha),
            ),
          ),
          const SizedBox(height: KoeSpace.s8),
          Text(
            '$solid solid · $note',
            style: KoeType.body.copyWith(
              fontSize: 12,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
