import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/ruby.dart';
import '../data/vocabulary.dart';
import '../theme.dart';
import '../ui/furigana.dart';

/// Word drill.
///
/// Same shape as the kana gate on purpose: see the word, say it out loud, say
/// what you think it means, *then* reveal. The example line matters more than
/// the gloss — a word is learned as a sentence you could actually use, not as
/// a dictionary entry.
class VocabDrillScreen extends StatefulWidget {
  const VocabDrillScreen({super.key, this.sessionId});

  final int? sessionId;

  @override
  State<VocabDrillScreen> createState() => _VocabDrillScreenState();
}

class _VocabDrillScreenState extends State<VocabDrillScreen> {
  final _cards = <VocabCard>[];
  int _index = 0;
  bool _revealed = false;
  int _known = 0;
  bool _loading = true;
  bool _finished = false;
  String? _error;
  int _seenTotal = 0;
  int _scriptTotal = 60;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final db = AppDatabase.instance;
      await db.seedVocab(coreWords.map((c) => c.id));
      final ids = await db.dueVocab(limit: 10);
      final cards = ids.map((id) => vocabById[id]).whereType<VocabCard>().toList();
      final progress = await db.vocabProgress();
      if (!mounted) return;
      setState(() {
        _cards
          ..clear()
          ..addAll(cards);
        _seenTotal = progress.seen;
        _scriptTotal = progress.total == 0 ? coreWords.length : progress.total;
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

  Future<void> _answer(bool correct) async {
    final card = _cards[_index];
    await AppDatabase.instance.recordVocab(card.id, correct: correct);
    final progress = await AppDatabase.instance.vocabProgress();
    if (!mounted) return;
    setState(() {
      if (correct) _known++;
      _seenTotal = progress.seen;
      if (_index + 1 >= _cards.length) {
        _finished = true;
      } else {
        _index++;
        _revealed = false;
      }
    });
  }

  Future<void> _close() async {
    if (widget.sessionId != null && _cards.isNotEmpty) {
      await AppDatabase.instance.completeSession(
        widget.sessionId!,
        spokenMinutes: 0,
      );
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
          'WORDS',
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
        child: Text(
          _error!,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall,
        ),
      );
    }
    if (_finished) return _buildFinished(theme, scheme);

    final card = _cards[_index];

    return Column(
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
              '$_seenTotal / $_scriptTotal seen',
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
        const Spacer(),
        Text(
          card.display,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 64,
            height: 1.25,
            fontWeight: FontWeight.w400,
          ),
        ),
        const SizedBox(height: 10),
        AnimatedOpacity(
          opacity: _revealed ? 1 : 0,
          duration: const Duration(milliseconds: 140),
          child: Column(
            children: [
              Text(
                '${card.kana}  ·  ${card.romaji}',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: KoeColor.vermilion,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                card.gloss,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 18),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    FuriganaText(
                      exampleRuby[card.id] ?? card.example,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      card.exampleGloss,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Spacer(),
        if (!_revealed) ...[
          Text(
            'Say it out loud, then say what it means.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => setState(() => _revealed = true),
            child: const Text('Show me'),
          ),
        ] else ...[
          Text(
            'Did you get it before the answer appeared?',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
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
                  child: const Text('I knew it'),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildFinished(ThemeData theme, ColorScheme scheme) {
    final total = _cards.length;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          total == 0 ? Icons.check_circle_outline : Icons.done_all,
          size: 44,
          color: KoeColor.matcha,
        ),
        const SizedBox(height: 16),
        Text(
          total == 0 ? 'Nothing due' : '$_known of $total',
          style: theme.textTheme.displaySmall,
        ),
        const SizedBox(height: 8),
        Text(
          total == 0
              ? 'Every word in this set is resting until its next review.'
              : 'Words you marked "not yet" come back tomorrow, not in a month.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 28),
        FilledButton(onPressed: _close, child: const Text('Done')),
      ],
    );
  }
}
