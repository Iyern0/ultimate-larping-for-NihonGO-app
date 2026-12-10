import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../data/grammar_turns.dart';
import '../data/scheduler.dart';
import '../services/fsrs.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';

/// One turn: hear the line, pick who you are talking to, say your reply aloud,
/// reveal, then grade yourself. The register choice happens before the answer.
class GrammarTurnPractice extends StatefulWidget {
  const GrammarTurnPractice({
    super.key,
    required this.title,
    required this.turns,
  });

  final String title;
  final List<GrammarTurn> turns;

  @override
  State<GrammarTurnPractice> createState() => _GrammarTurnPracticeState();
}

class _GrammarTurnPracticeState extends State<GrammarTurnPractice> {
  final Scheduler _scheduler = Scheduler();
  AudioPlayer? _player;

  int _index = 0;
  Audience _audience = Audience.friend;
  bool _revealed = false;
  bool _showEnglish = false;
  bool _showNote = false;

  GrammarTurn get _turn => widget.turns[_index];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _playPrompt());
  }

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  AudioPlayer _ensurePlayer() {
    final player = _player;
    if (player != null) return player;
    final created = AudioPlayer();
    _player = created;
    return created;
  }

  Future<void> _play(String asset) async {
    try {
      await _ensurePlayer().play(AssetSource(asset));
    } catch (_) {
      // A missing clip must never block the drill.
    }
  }

  void _playPrompt() => _play(_turn.promptAudio);

  void _reveal() {
    setState(() {
      _revealed = true;
      _showNote = false;
    });
    _play(_turn.replyFor(_audience).audioAsset);
  }

  Future<void> _grade(FsrsGrade grade) async {
    await _scheduler.grade('grammar', _turn.id, grade, now: DateTime.now());
    if (!mounted) return;
    if (grade == FsrsGrade.good) {
      _next();
    } else {
      setState(() => _showNote = true);
    }
  }

  void _next() {
    if (_index + 1 >= widget.turns.length) {
      Navigator.of(context).maybePop();
      return;
    }
    setState(() {
      _index++;
      _revealed = false;
      _showNote = false;
      _showEnglish = false;
    });
    _playPrompt();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final turn = _turn;
    final reply = turn.replyFor(_audience);

    return KoePage(
      eyebrow: widget.title.toUpperCase(),
      purpose: 'Pick who you are talking to, then answer out loud.',
      progress: (_index + 1, widget.turns.length),
      onEnd: () => Navigator.of(context).maybePop(),
      footer: _revealed ? _gradeRow(scheme) : null,
      primary: _revealed ? (_showNote ? 'Next' : null) : 'Reveal',
      onPrimary: _revealed ? (_showNote ? _next : null) : _reveal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _audienceRow(scheme),
          const SizedBox(height: KoeSpace.s16),
          _promptCard(scheme),
          if (_revealed) ...[
            const SizedBox(height: KoeSpace.s16),
            _replyCard(scheme, reply),
            if (_showNote) ...[
              const SizedBox(height: KoeSpace.s16),
              _noteCard(scheme, turn),
            ],
          ],
        ],
      ),
    );
  }

  Widget _audienceRow(ColorScheme scheme) {
    return Row(
      children: [
        for (final listener in Audience.values)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: KoeSpace.s4),
              child: GestureDetector(
                onTap: () => setState(() => _audience = listener),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: KoeSpace.s8),
                  decoration: koeSurface(
                    _audience == listener
                        ? scheme.primary.withValues(alpha: 0.14)
                        : scheme.surfaceContainerLow,
                    _audience == listener ? scheme.primary : scheme.outline,
                    radius: KoeRadius.chip,
                  ),
                  child: Text(
                    listener.label,
                    textAlign: TextAlign.center,
                    style: KoeType.body.copyWith(
                      fontSize: 13,
                      fontWeight: _audience == listener
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: _audience == listener
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _promptCard(ColorScheme scheme) {
    final turn = _turn;
    return Container(
      padding: const EdgeInsets.all(KoeSpace.s24),
      decoration: koeSurface(
        scheme.surfaceContainerLow,
        scheme.outline,
        radius: KoeRadius.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                onPressed: _playPrompt,
                icon: const Icon(Icons.volume_up_outlined),
                color: scheme.primary,
                tooltip: 'Play the line again',
              ),
              const SizedBox(width: KoeSpace.s8),
              Text('WHAT YOU HEAR', style: KoeType.label(scheme.onSurfaceVariant)),
            ],
          ),
          const SizedBox(height: KoeSpace.s8),
          Text(
            turn.promptJp,
            style: KoeType.title.copyWith(fontSize: 26, height: 1.45),
          ),
          const SizedBox(height: KoeSpace.s8),
          Text(
            turn.promptRomaji,
            style: KoeType.body.copyWith(
              fontSize: 13,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: KoeSpace.s12),
          GestureDetector(
            onTap: () => setState(() => _showEnglish = !_showEnglish),
            behavior: HitTestBehavior.opaque,
            child: Text(
              _showEnglish ? turn.promptEn : 'Tap to show what it means',
              style: KoeType.body.copyWith(
                fontSize: 13,
                color: _showEnglish ? scheme.onSurface : scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _replyCard(ColorScheme scheme, TurnReply reply) {
    final turn = _turn;
    return Container(
      padding: const EdgeInsets.all(KoeSpace.s24),
      decoration: koeSurface(
        scheme.primary.withValues(alpha: 0.08),
        scheme.primary.withValues(alpha: 0.4),
        radius: KoeRadius.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => _play(reply.audioAsset),
                icon: const Icon(Icons.volume_up_outlined),
                color: scheme.primary,
                tooltip: 'Play the answer',
              ),
              const SizedBox(width: KoeSpace.s8),
              Expanded(
                child: Text(
                  'YOU, TO A ${_audience.label.toUpperCase()}',
                  style: KoeType.label(scheme.primary),
                ),
              ),
            ],
          ),
          const SizedBox(height: KoeSpace.s8),
          Text(
            reply.jp,
            style: KoeType.title.copyWith(fontSize: 26, height: 1.45),
          ),
          if (reply.romaji.isNotEmpty) ...[
            const SizedBox(height: KoeSpace.s4),
            Text(
              reply.romaji,
              style: KoeType.body.copyWith(
                fontSize: 13,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          if (reply.note.isNotEmpty) ...[
            const SizedBox(height: KoeSpace.s8),
            Text(reply.note, style: KoeType.body.copyWith(fontSize: 13)),
          ],
          if (turn.alternatives.isNotEmpty) ...[
            const SizedBox(height: KoeSpace.s12),
            Text('OTHER WAYS', style: KoeType.label(scheme.onSurfaceVariant)),
            const SizedBox(height: KoeSpace.s4),
            for (final alt in turn.alternatives)
              Padding(
                padding: const EdgeInsets.only(top: KoeSpace.s4),
                child: GestureDetector(
                  onTap: () => _play(alt.audioAsset),
                  child: Text(
                    '${alt.register.label}: ${alt.jp}',
                    style: KoeType.body.copyWith(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _noteCard(ColorScheme scheme, GrammarTurn turn) {
    return Container(
      padding: const EdgeInsets.all(KoeSpace.s16),
      decoration: koeSurface(
        scheme.surfaceContainerHighest,
        scheme.outline,
        radius: KoeRadius.field,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('WHY', style: KoeType.label(scheme.onSurfaceVariant)),
          const SizedBox(height: KoeSpace.s8),
          if (turn.note.isNotEmpty)
            Text(turn.note, style: KoeType.body.copyWith(fontSize: 14)),
          if (turn.contrastJp.isNotEmpty) ...[
            const SizedBox(height: KoeSpace.s8),
            Text(
              'Instead of: ${turn.contrastJp}',
              style: KoeType.body.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: KoeSpace.s4),
            Text(
              turn.contrastWhy,
              style: KoeType.body.copyWith(
                fontSize: 13,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _gradeRow(ColorScheme scheme) {
    if (_showNote) return const SizedBox.shrink();
    return Row(
      children: [
        _gradeButton('Missed', FsrsGrade.again, scheme),
        const SizedBox(width: KoeSpace.s8),
        _gradeButton('Close', FsrsGrade.hard, scheme),
        const SizedBox(width: KoeSpace.s8),
        _gradeButton('Nailed it', FsrsGrade.good, scheme, filled: true),
      ],
    );
  }

  Widget _gradeButton(
    String label,
    FsrsGrade grade,
    ColorScheme scheme, {
    bool filled = false,
  }) {
    final style = filled
        ? FilledButton.styleFrom(minimumSize: const Size.fromHeight(48))
        : OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48));
    final child = Text(label);
    return Expanded(
      child: filled
          ? FilledButton(
              onPressed: () => _grade(grade),
              style: style,
              child: child,
            )
          : OutlinedButton(
              onPressed: () => _grade(grade),
              style: style,
              child: child,
            ),
    );
  }
}
