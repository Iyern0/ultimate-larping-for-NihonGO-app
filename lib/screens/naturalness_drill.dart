import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/naturalness.dart';
import '../theme.dart';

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
    await AppDatabase.instance
        .recordDrill(_table, _cards[_index].id, correct: saidIt);
    final progress = await AppDatabase.instance.drillProgress(_table);
    if (!mounted) return;
    setState(() {
      if (saidIt) _said++;
      _seenTotal = progress.seen;
      if (_index + 1 >= _cards.length) {
        _finished = true;
      } else {
        _index++;
      }
    });
  }

  Future<void> _close() async {
    if (widget.sessionId != null && _cards.isNotEmpty) {
      await AppDatabase.instance
          .completeSession(widget.sessionId!, spokenMinutes: 0);
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(icon: const Icon(Icons.close), onPressed: _close),
        title: Text(
          'NATURALNESS',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
            color: scheme.onSurfaceVariant,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: _buildBody(theme, scheme),
        ),
      ),
    );
  }

  Widget _buildBody(ThemeData theme, ColorScheme scheme) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (_error != null) {
      return Center(
        child: Text(_error!,
            textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
      );
    }
    if (_finished) return _buildFinished(theme, scheme);

    final card = _cards[_index];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              '${_index + 1} / ${_cards.length}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const Spacer(),
            Text(
              '$_seenTotal / $_allTotal seen',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: KoeColor.matcha,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: (_index + 1) / _cards.length,
            minHeight: 4,
            backgroundColor: scheme.surfaceContainerHighest,
            valueColor: const AlwaysStoppedAnimation(KoeColor.vermilion),
          ),
        ),
        const SizedBox(height: 40),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: KoeColor.matcha.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            card.kind.label.toUpperCase(),
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: KoeColor.matcha,
            ),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          card.prompt,
          style: theme.textTheme.titleLarge?.copyWith(height: 1.45),
        ),
        const SizedBox(height: 24),
        Text(
          card.target,
          style: const TextStyle(
            fontSize: 30,
            height: 1.4,
            fontWeight: FontWeight.w500,
            color: KoeColor.vermilion,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          card.note,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
            height: 1.55,
          ),
        ),
        const Spacer(),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => _answer(false),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  side: BorderSide(color: scheme.outline),
                  foregroundColor: scheme.onSurface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text('Skipped'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: () => _answer(true),
                child: const Text('Said it'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildFinished(ThemeData theme, ColorScheme scheme) {
    final total = _cards.length;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(total == 0 ? Icons.check_circle_outline : Icons.record_voice_over,
            size: 44, color: KoeColor.matcha),
        const SizedBox(height: 16),
        Text(total == 0 ? 'Nothing due' : '$_said of $total',
            style: theme.textTheme.displaySmall),
        const SizedBox(height: 8),
        Text(
          total == 0
              ? 'Every card is resting until its next review.'
              : 'A filler you decided on beats a filler that never came.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 28),
        FilledButton(onPressed: _close, child: const Text('Done')),
      ],
    );
  }
}
