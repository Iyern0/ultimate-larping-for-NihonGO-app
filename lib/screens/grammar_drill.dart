import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/grammar.dart';
import '../theme.dart';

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
    await AppDatabase.instance
        .recordDrill(_table, _patterns[_index].id, correct: saidThree);
    final progress = await AppDatabase.instance.drillProgress(_table);
    if (!mounted) return;
    setState(() {
      if (saidThree) _spoken++;
      _seenTotal = progress.seen;
      if (_index + 1 >= _patterns.length) {
        _finished = true;
      } else {
        _index++;
      }
    });
  }

  Future<void> _close() async {
    if (widget.sessionId != null && _patterns.isNotEmpty) {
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
          'GRAMMAR',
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

    final pattern = _patterns[_index];

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${_index + 1} / ${_patterns.length}',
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
              value: (_index + 1) / _patterns.length,
              minHeight: 4,
              backgroundColor: scheme.surfaceContainerHighest,
              valueColor: const AlwaysStoppedAnimation(KoeColor.vermilion),
            ),
          ),
          const SizedBox(height: 28),
          Text(pattern.name, style: theme.textTheme.displaySmall),
          const SizedBox(height: 10),
          Text(
            pattern.frame,
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.55),
          ),
          const SizedBox(height: 22),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                Text(pattern.example, style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  pattern.exampleGloss,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          Text(
            'NOW SAY THREE OF YOUR OWN',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < pattern.prompts.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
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
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      pattern.prompts[i],
                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 24),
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
                  child: const Text('Not yet'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: () => _answer(true),
                  child: const Text('Said all three'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildFinished(ThemeData theme, ColorScheme scheme) {
    final total = _patterns.length;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(total == 0 ? Icons.check_circle_outline : Icons.done_all,
            size: 44, color: KoeColor.matcha),
        const SizedBox(height: 16),
        Text(total == 0 ? 'Nothing due' : '$_spoken of $total',
            style: theme.textTheme.displaySmall),
        const SizedBox(height: 8),
        Text(
          total == 0
              ? 'Every pattern is resting until its next review.'
              : 'A pattern you have said out loud is a pattern you can use.',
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
