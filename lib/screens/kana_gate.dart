import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/kana.dart';
import '../theme.dart';
import '../ui/card_face.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';

/// Read-aloud kana drill.
///
/// The order is deliberate: see the glyph, say it, *then* reveal. Tapping to
/// reveal before speaking turns this into a recognition game, which is the
/// thing it is meant not to be.
class KanaGateScreen extends StatefulWidget {
  const KanaGateScreen({super.key, this.sessionId, this.script = 'hiragana'});

  final int? sessionId;
  final String script;

  @override
  State<KanaGateScreen> createState() => _KanaGateScreenState();
}

class _KanaGateScreenState extends State<KanaGateScreen> {
  final _cards = <KanaCard>[];
  int _index = 0;
  bool _revealed = false;
  bool _submitting = false;
  int _known = 0;
  int _answered = 0;
  bool _loading = true;
  bool _finished = false;
  String? _error;
  int _scriptSeen = 0;
  int _scriptTotal = 46;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final db = AppDatabase.instance;
      await db.seedKana(
        kanaByScript[widget.script]!.map((c) => c.id),
        widget.script,
      );
      final ids = await db.dueKana(widget.script, limit: 10);
      final cards = ids.map(kanaById).whereType<KanaCard>().toList();
      final progress = await db.kanaProgress(widget.script);
      if (!mounted) return;
      setState(() {
        _cards
          ..clear()
          ..addAll(cards);
        _scriptSeen = progress.seen;
        _scriptTotal = progress.total == 0 ? 46 : progress.total;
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
      await AppDatabase.instance.recordKana(card.id, correct: correct);
      final progress = await AppDatabase.instance.kanaProgress(widget.script);
      if (!mounted) return;
      setState(() {
        _answered++;
        if (correct) _known++;
        _scriptSeen = progress.seen;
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
        eyebrow: 'KANA',
        purpose: 'Dealing your glyphs.',
        child: Padding(
          padding: EdgeInsets.only(top: KoeSpace.s32),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
    }

    if (_error != null) {
      return KoePage(
        eyebrow: 'KANA',
        purpose: 'This script could not be read.',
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
      eyebrow: 'KANA GATE · ${widget.script.toUpperCase()}',
      purpose: _revealed
          ? 'Did you get it before the answer appeared?'
          : 'Say it out loud first.',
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
        prompt: card.glyph,
        promptSize: 132,
        revealed: _revealed,
        reading: card.romaji,
        chips: [
          widget.script,
          '$_scriptSeen / $_scriptTotal seen',
        ],
      ),
    );
  }

  Widget _finishedPage() {
    final scheme = Theme.of(context).colorScheme;
    final total = _cards.length;
    return KoePage(
      eyebrow: 'KANA GATE',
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
                  ? 'Every kana in this script is resting until its next review.'
                  : 'Whatever you marked "not yet" comes back sooner, not never.',
              textAlign: TextAlign.center,
              style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
