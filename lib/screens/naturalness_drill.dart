import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/naturalness.dart';
import '../theme.dart';
import '../ui/card_face.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';

/// Production drill: the target is always visible. You are not being tested on
/// recall — you are rehearsing something that has to come out without thought.
class NaturalnessDrillScreen extends StatefulWidget {
  const NaturalnessDrillScreen({super.key, this.sessionId});

  final int? sessionId;

  @override
  State<NaturalnessDrillScreen> createState() => _NaturalnessDrillScreenState();
}

class _NaturalnessDrillScreenState extends State<NaturalnessDrillScreen> {
  static const _table = 'naturalness_state';

  final _cards = <NaturalnessCard>[];
  int _index = 0;
  int _said = 0;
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
      await db.seedDrill(_table, naturalnessCards.map((c) => c.id));
      final ids = await db.dueDrill(_table, limit: 8);
      final cards =
          ids.map((id) => naturalnessById[id]).whereType<NaturalnessCard>().toList();
      final progress = await db.drillProgress(_table);
      if (!mounted) return;
      setState(() {
        _cards
          ..clear()
          ..addAll(cards);
        _seenTotal = progress.seen;
        _allTotal = progress.total == 0 ? naturalnessCards.length : progress.total;
        _loading = false;
        _finished = cards.isEmpty;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _answer(bool saidIt) async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      await AppDatabase.instance
          .recordDrill(_table, _cards[_index].id, correct: saidIt);
      final progress = await AppDatabase.instance.drillProgress(_table);
      if (!mounted) return;
      setState(() {
        _answered++;
        if (saidIt) _said++;
        _seenTotal = progress.seen;
        _submitting = false;
        if (_index + 1 >= _cards.length) {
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
        eyebrow: 'NATURALNESS',
        purpose: 'Dealing your phrases.',
        child: Padding(
          padding: EdgeInsets.only(top: KoeSpace.s32),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
    }

    if (_error != null) {
      return KoePage(
        eyebrow: 'NATURALNESS',
        purpose: 'Your phrases could not be read.',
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

    final card = _cards[_index];
    final scheme = Theme.of(context).colorScheme;
    final left = _cards.length - _index;

    return KoePage(
      eyebrow: 'NATURALNESS',
      purpose: 'Say the target out loud. It stays on screen on purpose.',
      progress: (_index + 1, _cards.length),
      scroll: false,
      onEnd: _close,
      exitWarning: '$left ${left == 1 ? 'card' : 'cards'} left in this session.',
      footer: BinaryAnswerRow(
        enabled: !_submitting,
        onMissed: () => _answer(false),
        onKnown: () => _answer(true),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(KoeSpace.s24),
                    decoration: koeSurface(
                      scheme.surfaceContainerLow,
                      scheme.outline,
                      radius: KoeRadius.card,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: KoeSpace.s8,
                            vertical: KoeSpace.s4,
                          ),
                          decoration: BoxDecoration(
                            color: KoeColor.matcha.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(KoeRadius.chip),
                          ),
                          child: Text(
                            card.kind.label.toUpperCase(),
                            style: KoeType.label(KoeColor.matcha),
                          ),
                        ),
                        const SizedBox(height: KoeSpace.s16),
                        Text(card.prompt,
                            style: KoeType.title.copyWith(height: 1.45)),
                        const SizedBox(height: KoeSpace.s16),
                        Text(
                          card.target,
                          style: KoeType.title.copyWith(
                            fontSize: 28,
                            height: 1.4,
                            color: KoeColor.vermilion,
                          ),
                        ),
                        const SizedBox(height: KoeSpace.s12),
                        Text(
                          card.note,
                          style: KoeType.body.copyWith(
                            fontSize: 13,
                            height: 1.55,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: KoeSpace.s16),
                        Text(
                          '$_seenTotal / $_allTotal seen',
                          style: KoeType.number
                              .copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _finishedPage() {
    final scheme = Theme.of(context).colorScheme;
    final total = _cards.length;
    return KoePage(
      eyebrow: 'NATURALNESS',
      purpose: total == 0 ? 'Nothing due right now.' : 'Session finished.',
      primary: 'Back to Today',
      onPrimary: _close,
      scroll: false,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              total == 0 ? Icons.check_circle_outline : Icons.record_voice_over,
              size: 44,
              color: KoeColor.matcha,
            ),
            const SizedBox(height: KoeSpace.s16),
            Text(
              total == 0 ? 'Nothing due' : '$_said of $total',
              style: KoeType.display.copyWith(fontSize: 40),
            ),
            const SizedBox(height: KoeSpace.s8),
            Text(
              total == 0
                  ? 'Every card is resting until its next review.'
                  : 'A filler you decided on beats a filler that never came.',
              textAlign: TextAlign.center,
              style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
