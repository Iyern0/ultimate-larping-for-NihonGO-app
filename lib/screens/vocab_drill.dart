import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/ruby.dart';
import '../data/vocabulary.dart';
import '../theme.dart';
import '../ui/card_face.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';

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
  bool _submitting = false;
  int _known = 0;
  int _answered = 0;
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
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      final card = _cards[_index];
      await AppDatabase.instance.recordVocab(card.id, correct: correct);
      final progress = await AppDatabase.instance.vocabProgress();
      if (!mounted) return;
      setState(() {
        _answered++;
        if (correct) _known++;
        _seenTotal = progress.seen;
        _submitting = false;
        if (_index + 1 >= _cards.length) {
          _finished = true;
        } else {
          _index++;
          _revealed = false;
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
      await AppDatabase.instance.completeSession(
        widget.sessionId!,
        spokenMinutes: 0,
      );
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const KoePage(
        eyebrow: 'WORDS',
        purpose: 'Dealing your cards.',
        child: Padding(
          padding: EdgeInsets.only(top: KoeSpace.s32),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
    }

    if (_error != null) {
      return KoePage(
        eyebrow: 'WORDS',
        purpose: 'Your words could not be read.',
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
    final left = _cards.length - _index;

    return KoePage(
      eyebrow: 'WORDS',
      purpose: _revealed
          ? 'Did you know it before the answer appeared?'
          : 'Say it out loud, then say what it means.',
      progress: (_index + 1, _cards.length),
      scroll: false,
      onEnd: _close,
      exitWarning: '$left ${left == 1 ? 'card' : 'cards'} left in this session.',
      primary: _revealed ? null : 'Show answer',
      onPrimary: () => setState(() => _revealed = true),
      footer: _revealed
          ? BinaryAnswerRow(
              enabled: !_submitting,
              onMissed: () => _answer(false),
              onKnown: () => _answer(true),
            )
          : null,
      child: CardFace(
        prompt: card.display,
        revealed: _revealed,
        reading: '${card.kana}  ·  ${card.romaji}',
        meaning: card.gloss,
        example: exampleRuby[card.id] ?? card.example,
        translation: card.exampleGloss,
        chips: ['word', '$_seenTotal / $_scriptTotal seen'],
      ),
    );
  }

  Widget _finishedPage() {
    final scheme = Theme.of(context).colorScheme;
    final total = _cards.length;
    return KoePage(
      eyebrow: 'WORDS',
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
              total == 0 ? 'Nothing due' : '$_known of $total',
              style: KoeType.display.copyWith(fontSize: 40),
            ),
            const SizedBox(height: KoeSpace.s8),
            Text(
              total == 0
                  ? 'Every word in this set is resting until its next review.'
                  : 'Words you marked "not yet" come back tomorrow, not in a month.',
              textAlign: TextAlign.center,
              style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
