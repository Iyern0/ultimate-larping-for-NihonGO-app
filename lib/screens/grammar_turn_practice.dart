import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/grammar_turns.dart';
import '../data/scheduler.dart';
import '../services/fsrs.dart';
import '../theme.dart';
import '../ui/page.dart';
import '../ui/shadow_loop_bar.dart';
import '../ui/tappable_jp_text.dart';
import '../ui/tokens.dart';

/// Chat roleplay turn: hear the incoming line, pick who you are talking to
/// (Friend / Colleague / Stranger), say your reply aloud, compare with the
/// natural model + textbook contrast, then grade yourself.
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
    _player?.dispose().catchError((_) {});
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
      final player = _ensurePlayer();
      await player.stop().catchError((_) {});
      await player.play(AssetSource(asset));
    } catch (_) {
      // A missing clip must never block the drill.
    }
  }

  void _playPrompt() => _play(_turn.promptAudio);

  void _reveal() {
    HapticFeedback.selectionClick();
    setState(() {
      _revealed = true;
      _showNote = false;
    });
    _play(_turn.replyFor(_audience).audioAsset);
  }

  Future<void> _grade(FsrsGrade grade) async {
    HapticFeedback.lightImpact();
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
      Navigator.of(context).pop();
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
    final brightness = Theme.of(context).brightness;
    final turn = _turn;
    final reply = turn.replyFor(_audience);

    return KoePage(
      eyebrow: widget.title.toUpperCase(),
      jpMark: '会',
      purpose: 'Pick who you are talking to, then answer out loud.',
      progress: (_index + 1, widget.turns.length),
      onEnd: () => Navigator.of(context).pop(),
      footer: _revealed ? _gradeRow(scheme, brightness) : null,
      primary: _revealed ? (_showNote ? 'Next' : null) : 'Reveal',
      onPrimary: _revealed ? (_showNote ? _next : null) : _reveal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _audienceRow(scheme, brightness),
          const SizedBox(height: KoeSpace.s16),
          _promptCard(scheme, brightness),
          if (_revealed) ...[
            const SizedBox(height: KoeSpace.s16),
            _replyCard(scheme, brightness, reply),
            if (_showNote) ...[
              const SizedBox(height: KoeSpace.s16),
              _noteCard(scheme, brightness, turn),
            ],
          ],
        ],
      ),
    );
  }

  Widget _audienceRow(ColorScheme scheme, Brightness brightness) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(KoeRadius.chip),
      ),
      child: Row(
        children: [
          for (final listener in Audience.values)
            Expanded(
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _audience = listener);
                },
                child: AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                  decoration: _audience == listener
                      ? koeElevatedSurface(
                          brightness,
                          scheme.surfaceContainerLow,
                          scheme.outline,
                          radius: KoeRadius.chip,
                        )
                      : const BoxDecoration(color: Colors.transparent),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      listener.label,
                      maxLines: 1,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: KoeType.fontDisplay,
                        fontSize: 13,
                        fontWeight: _audience == listener
                            ? FontWeight.w700
                            : FontWeight.w600,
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
      ),
    );
  }

  Widget _promptCard(ColorScheme scheme, Brightness brightness) {
    final turn = _turn;
    return Container(
      padding: const EdgeInsets.all(KoeSpace.s24),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(22),
          topRight: Radius.circular(22),
          bottomLeft: Radius.circular(6),
          bottomRight: Radius.circular(22),
        ),
        boxShadow: brightness == Brightness.dark
            ? null
            : const [
                BoxShadow(
                  offset: Offset(0, 6),
                  blurRadius: 18,
                  color: Color(0x0A183033),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(KoeRadius.chip),
                onTap: _playPrompt,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: koeSurface(
                    scheme.primary.withValues(alpha: 0.14),
                    Colors.transparent,
                    radius: KoeRadius.chip,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.volume_up_rounded,
                        size: 17,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'WHAT YOU HEAR',
                        style: KoeType.label(scheme.primary),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: KoeSpace.s12),
          TappableJpText(
            turn.promptJp,
            style: KoeType.title.copyWith(fontSize: 25, height: 1.45),
          ),
          const SizedBox(height: KoeSpace.s8),
          Text(
            turn.promptRomaji,
            style: KoeType.body.copyWith(
              fontSize: 13,
              color: scheme.primary,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: KoeSpace.s12),
          GestureDetector(
            onTap: () => setState(() => _showEnglish = !_showEnglish),
            behavior: HitTestBehavior.opaque,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: koeSurface(
                scheme.surfaceContainerHigh.withValues(alpha: 0.7),
                Colors.transparent,
                radius: KoeRadius.field,
              ),
              child: Text(
                _showEnglish ? turn.promptEn : 'Tap to show what it means',
                style: KoeType.body.copyWith(
                  fontSize: 13,
                  color:
                      _showEnglish ? scheme.onSurface : scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _replyCard(
    ColorScheme scheme,
    Brightness brightness,
    TurnReply reply,
  ) {
    final turn = _turn;
    final isDark = brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(KoeSpace.s24),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: isDark ? 0.16 : 0.10),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(22),
          topRight: Radius.circular(22),
          bottomLeft: Radius.circular(22),
          bottomRight: Radius.circular(6),
        ),
        border: Border.all(
          color: scheme.primary.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(KoeRadius.chip),
                onTap: () => _play(reply.audioAsset),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: koeSurface(
                    scheme.primary.withValues(alpha: 0.16),
                    Colors.transparent,
                    radius: KoeRadius.chip,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.volume_up_rounded,
                        size: 17,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'YOU, TO A ${_audience.label.toUpperCase()}',
                        style: KoeType.label(scheme.primary),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: KoeSpace.s12),
          TappableJpText(
            reply.jp,
            style: KoeType.title.copyWith(fontSize: 25, height: 1.45),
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
            Text(
              'OTHER WAYS',
              style: KoeType.label(scheme.onSurfaceVariant),
            ),
            const SizedBox(height: KoeSpace.s8),
            Wrap(
              spacing: KoeSpace.s8,
              runSpacing: KoeSpace.s8,
              children: [
                for (final alt in turn.alternatives)
                  ActionChip(
                    avatar: Icon(
                      Icons.volume_up_rounded,
                      size: 15,
                      color: scheme.primary,
                    ),
                    label: Text('${alt.register.label}: ${alt.jp}'),
                    onPressed: () => _play(alt.audioAsset),
                  ),
              ],
            ),
          ],
          const SizedBox(height: KoeSpace.s12),
          ShadowLoopBar(
            audioAsset: reply.audioAsset,
            ttsText: reply.jp,
          ),
        ],
      ),
    );
  }

  Widget _noteCard(
    ColorScheme scheme,
    Brightness brightness,
    GrammarTurn turn,
  ) {
    final gold = KoeColor.gold(brightness);
    return Container(
      padding: const EdgeInsets.all(KoeSpace.s16),
      decoration: koeSurface(
        gold.withValues(alpha: 0.12),
        gold.withValues(alpha: 0.35),
        radius: KoeRadius.field,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('WHY THIS SOUNDS NATURAL', style: KoeType.label(gold)),
          const SizedBox(height: KoeSpace.s8),
          if (turn.note.isNotEmpty)
            Text(turn.note, style: KoeType.body.copyWith(fontSize: 14)),
          if (turn.contrastJp.isNotEmpty) ...[
            const SizedBox(height: KoeSpace.s8),
            Text(
              'Textbook stiff: ${turn.contrastJp}',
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

  Widget _gradeRow(ColorScheme scheme, Brightness brightness) {
    if (_showNote) return const SizedBox.shrink();
    return Row(
      children: [
        _gradeButton('Missed', FsrsGrade.again, scheme, brightness),
        const SizedBox(width: KoeSpace.s8),
        _gradeButton('Close', FsrsGrade.hard, scheme, brightness),
        const SizedBox(width: KoeSpace.s8),
        _gradeButton('Nailed it', FsrsGrade.good, scheme, brightness,
            filled: true),
      ],
    );
  }

  Widget _gradeButton(
    String label,
    FsrsGrade grade,
    ColorScheme scheme,
    Brightness brightness, {
    bool filled = false,
  }) {
    final color = KoeColor.forGrade(brightness, grade);
    return Expanded(
      child: filled
          ? FilledButton(
              onPressed: () => _grade(grade),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              child: Text(label),
            )
          : OutlinedButton(
              onPressed: () => _grade(grade),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                backgroundColor: color.withValues(alpha: 0.12),
                foregroundColor: color,
                side: BorderSide(color: color.withValues(alpha: 0.4)),
              ),
              child: Text(label),
            ),
    );
  }
}
