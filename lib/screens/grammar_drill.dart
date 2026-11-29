import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/grammar.dart';
import '../theme.dart';
import '../ui/card_face.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';

/// One pattern, then three sentences of your own, out loud. Reading the
/// explanation is not the pass condition; producing three sentences is.
class GrammarDrillScreen extends StatefulWidget {
  const GrammarDrillScreen({super.key, this.sessionId});

  final int? sessionId;

  @override
  State<GrammarDrillScreen> createState() => _GrammarDrillScreenState();
}

class _GrammarDrillScreenState extends State<GrammarDrillScreen> {
  static const _table = 'grammar_state';

  final _patterns = <GrammarPattern>[];
  int _index = 0;
  int _spoken = 0;
  int _answered = 0;
  bool _submitting = false;
  bool _loading = true;
  bool _finished = false;
  String? _error;
  int _seenTotal = 0;
  int _allTotal = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final db = AppDatabase.instance;
      await db.seedDrill(_table, grammarPatterns.map((p) => p.id));
      final ids = await db.dueDrill(_table, limit: 5);
      final patterns =
          ids.map((id) => grammarById[id]).whereType<GrammarPattern>().toList();
      final progress = await db.drillProgress(_table);
      if (!mounted) return;
      setState(() {
        _patterns
          ..clear()
          ..addAll(patterns);
        _seenTotal = progress.seen;
        _allTotal = progress.total == 0 ? grammarPatterns.length : progress.total;
        _loading = false;
        _finished = patterns.isEmpty;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _answer(bool saidThree) async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      await AppDatabase.instance
          .recordDrill(_table, _patterns[_index].id, correct: saidThree);
      final progress = await AppDatabase.instance.drillProgress(_table);
      if (!mounted) return;
      setState(() {
        _answered++;
        if (saidThree) _spoken++;
        _seenTotal = progress.seen;
        _submitting = false;
        if (_index + 1 >= _patterns.length) {
          _finished = true;
        } else {
          _index++;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save review: $e')),
      );
    }
  }

  Future<void> _close() async {
    if (widget.sessionId != null && _answered > 0) {
      await AppDatabase.instance
          .completeSession(widget.sessionId!, spokenMinutes: 0);
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const KoePage(
        eyebrow: 'GRAMMAR',
        purpose: 'Dealing your patterns.',
        child: Padding(
          padding: EdgeInsets.only(top: KoeSpace.s32),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
    }

    if (_error != null) {
      return KoePage(
        eyebrow: 'GRAMMAR',
        purpose: 'Your patterns could not be read.',
        onEnd: _close,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Something went wrong while loading this set.',
              style: KoeType.body.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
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

    if (_finished) return _finishedPage();

    final scheme = Theme.of(context).colorScheme;
    final pattern = _patterns[_index];
    final left = _patterns.length - _index;

    return KoePage(
      eyebrow: 'GRAMMAR',
      purpose: 'Use it in three sentences of your own, out loud.',
      progress: (_index + 1, _patterns.length),
      onEnd: _close,
      exitWarning: '$left ${left == 1 ? 'pattern' : 'patterns'} left in this session.',
      footer: BinaryAnswerRow(
        enabled: !_submitting,
        onMissed: () => _answer(false),
        onKnown: () => _answer(true),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(pattern.name, style: KoeType.display.copyWith(fontSize: 34)),
          const SizedBox(height: KoeSpace.s8),
          Text(pattern.frame, style: KoeType.body),
          const SizedBox(height: KoeSpace.s16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: KoeSpace.s16,
              vertical: KoeSpace.s12,
            ),
            decoration: koeSurface(
              scheme.surfaceContainerLow,
              scheme.outline,
              radius: KoeRadius.field,
            ),
            child: Column(
              children: [
                Text(pattern.example, style: KoeType.title.copyWith(fontSize: 17)),
                const SizedBox(height: KoeSpace.s4),
                Text(
                  pattern.exampleGloss,
                  textAlign: TextAlign.center,
                  style: KoeType.body.copyWith(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: KoeSpace.s24),
          Text(
            'NOW SAY THREE OF YOUR OWN',
            style: KoeType.label(scheme.onSurfaceVariant),
          ),
          const SizedBox(height: KoeSpace.s12),
          for (var i = 0; i < pattern.prompts.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: KoeSpace.s8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    margin: const EdgeInsets.only(top: 1),
                    decoration: const BoxDecoration(
                      color: KoeColor.vermilion,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: scheme.onPrimary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      pattern.prompts[i],
                      style: KoeType.body,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: KoeSpace.s8),
          Text(
            '$_seenTotal / $_allTotal patterns seen',
            style: KoeType.number.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _finishedPage() {
    final scheme = Theme.of(context).colorScheme;
    final total = _patterns.length;
    return KoePage(
      eyebrow: 'GRAMMAR',
      purpose: total == 0 ? 'Nothing due right now.' : 'Session finished.',
      primary: 'Back to Today',
      onPrimary: _close,
      scroll: false,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              total == 0 ? Icons.check_circle_outline : Icons.done_all,
              size: 44,
              color: KoeColor.matcha,
            ),
            const SizedBox(height: KoeSpace.s16),
            Text(
              total == 0 ? 'Nothing due' : '$_spoken of $total',
              style: KoeType.display.copyWith(fontSize: 40),
            ),
            const SizedBox(height: KoeSpace.s8),
            Text(
              total == 0
                  ? 'Every pattern is resting until its next review.'
                  : 'A pattern you have said out loud is a pattern you can use.',
              textAlign: TextAlign.center,
              style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
