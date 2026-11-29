import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/kana.dart';
import '../theme.dart';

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
  int _known = 0;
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
    final card = _cards[_index];
    await AppDatabase.instance.recordKana(card.id, correct: correct);
    final progress = await AppDatabase.instance.kanaProgress(widget.script);
    if (!mounted) return;
    setState(() {
      if (correct) _known++;
      _scriptSeen = progress.seen;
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
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: _close,
        ),
        title: Text(
          'KANA GATE',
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
      ),    );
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
    final progress = (_index + 1) / _cards.length;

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
              '$_scriptSeen / $_scriptTotal seen',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: KoeColor.matcha,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 4,
            backgroundColor: scheme.surfaceContainerHighest,
            valueColor: const AlwaysStoppedAnimation(KoeColor.vermilion),
          ),
        ),
        const Spacer(),
        Text(
          card.glyph,
          style: const TextStyle(
            fontSize: 132,
            height: 1.1,
            fontWeight: FontWeight.w400,
          ),
        ),
        const SizedBox(height: 12),
        AnimatedOpacity(
          opacity: _revealed ? 1 : 0,
          duration: const Duration(milliseconds: 140),
          child: Text(
            card.romaji,
            style: theme.textTheme.headlineSmall?.copyWith(
              color: KoeColor.vermilion,
              letterSpacing: 1,
            ),
          ),
        ),
        const Spacer(),
        if (!_revealed) ...[
          Text(
            'Say it out loud first.',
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
              ? 'Every kana in this script is resting until its next review.'
              : 'Whatever you marked "not yet" comes back sooner, not never.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 28),
        FilledButton(
          onPressed: _close,
          child: const Text('Done'),
        ),
      ],
    );
  }
}
