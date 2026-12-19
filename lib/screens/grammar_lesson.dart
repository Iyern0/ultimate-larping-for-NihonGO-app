import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/grammar_lessons.dart';
import '../data/grammar_turns.dart';
import '../theme.dart';
import '../ui/koe_craft.dart';
import '../ui/page.dart';
import '../ui/shadow_loop_bar.dart';
import '../ui/tappable_jp_text.dart';
import '../ui/tokens.dart';
import 'grammar_turn_practice.dart';

/// Soft chat-roleplay grammar lesson: hear the native stance line, match the
/// listener register, snap natural spoken contractions, reply out loud in a
/// 2-sided chat bubble flow, and shadow rhythm chunks before the 20 turns.
class GrammarLessonScreen extends StatefulWidget {
  const GrammarLessonScreen({
    super.key,
    required this.unit,
    required this.lesson,
  });

  final GrammarUnit unit;
  final GrammarLesson lesson;

  @override
  State<GrammarLessonScreen> createState() => _GrammarLessonScreenState();
}

enum _Stage { model, register, contract, respond, shadow, done }

class _GrammarLessonScreenState extends State<GrammarLessonScreen> {
  AudioPlayer? _player;
  _Stage _stage = _Stage.model;

  int? _pickedRegister;
  late final List<TextEditingController> _contracts = List.generate(
    widget.lesson.contracts.length,
    (_) => TextEditingController(),
  );
  late final List<bool?> _contractResult =
      List<bool?>.filled(widget.lesson.contracts.length, null);
  int? _pickedReply;
  bool _saidOutLoud = false;
  late final List<bool> _chunksSaid =
      List<bool>.filled(widget.lesson.chunks.length, false);

  GrammarLesson get _lesson => widget.lesson;

  @override
  void dispose() {
    _player?.dispose().catchError((_) {});
    for (final controller in _contracts) {
      controller.dispose();
    }
    super.dispose();
  }

  AudioPlayer _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;
    final created = AudioPlayer();
    _player = created;
    return created;
  }

  Future<void> _play(String? asset) async {
    if (asset == null) return;
    try {
      final player = _ensurePlayer();
      await player.stop().catchError((_) {});
      await player.play(AssetSource(asset));
    } catch (_) {
      // A missing clip or audio backend issue must never block the lesson.
    }
  }

  void _advance() {
    final stages = _Stage.values;
    final index = stages.indexOf(_stage);
    if (index < stages.length - 1) setState(() => _stage = stages[index + 1]);
  }

  bool _contractsCorrect() => _contractResult.every((r) => r == true);

  void _checkContracts() {
    setState(() {
      for (var i = 0; i < _lesson.contracts.length; i++) {
        _contractResult[i] = _normalise(_contracts[i].text) ==
            _normalise(_lesson.contracts[i].casual);
      }
    });
  }

  void _revealContracts() {
    setState(() {
      for (var i = 0; i < _lesson.contracts.length; i++) {
        _contracts[i].text = _lesson.contracts[i].casual;
        _contractResult[i] = true;
      }
    });
  }

  static String _normalise(String value) =>
      value.replaceAll(RegExp(r'[\s。、,.!?！？]'), '').trim();

  void _openTurns() {
    Navigator.of(context).pushReplacement<void, void>(
      MaterialPageRoute<void>(
        builder: (_) => GrammarTurnPractice(
          title: widget.unit.title,
          turns: widget.unit.turns,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final index = _Stage.values.indexOf(_stage);
    final isLast = _stage == _Stage.done;

    return KoePage(
      eyebrow: 'GRAMMAR · ${widget.unit.title.toUpperCase()}',
      jpMark: '話',
      purpose: 'One move, then use it.',
      progress: (index + 1, _Stage.values.length),
      scroll: false,
      onEnd: () => Navigator.of(context).pop(),
      footer: isLast
          ? null
          : _Footer(
              label: _primaryLabel(),
              enabled: _primaryEnabled(),
              onPressed: _primaryAction,
              secondary: _secondaryLabel(),
              onSecondary: _secondaryAction(),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: SingleChildScrollView(child: _stageBody())),
        ],
      ),
    );
  }

  String _primaryLabel() => switch (_stage) {
        _Stage.model => 'Next',
        _Stage.register => _pickedRegister == null ? 'Pick one' : 'Next',
        _Stage.contract => _contractsCorrect() ? 'Next' : 'Check',
        _Stage.respond => _pickedReply == null ? 'Pick a reply' : 'Next',
        _Stage.shadow => 'Finish',
        _Stage.done => 'Use it in 20 turns',
      };

  bool _primaryEnabled() => switch (_stage) {
        _Stage.model => true,
        _Stage.register => _pickedRegister != null,
        _Stage.contract => true,
        _Stage.respond => _pickedReply != null && _saidOutLoud,
        _Stage.shadow => true,
        _Stage.done => true,
      };

  void _primaryAction() {
    HapticFeedback.selectionClick();
    switch (_stage) {
      case _Stage.contract:
        if (!_contractsCorrect()) {
          _checkContracts();
          return;
        }
      case _Stage.done:
        _openTurns();
        return;
      default:
    }
    _advance();
  }

  String? _secondaryLabel() => switch (_stage) {
        _Stage.contract => 'Show me',
        _Stage.shadow => 'Not yet',
        _Stage.done => null,
        _ => null,
      };

  VoidCallback? _secondaryAction() => switch (_stage) {
        _Stage.contract => _revealContracts,
        _Stage.shadow => _advance,
        _ => null,
      };

  Widget _stageBody() => switch (_stage) {
        _Stage.model => _modelStage(),
        _Stage.register => _registerStage(),
        _Stage.contract => _contractStage(),
        _Stage.respond => _respondStage(),
        _Stage.shadow => _shadowStage(),
        _Stage.done => _doneStage(),
      };

  Widget _chatBubble({
    required Widget child,
    bool outgoing = false,
    Color? borderColor,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bg = outgoing
        ? scheme.primary.withValues(
            alpha: theme.brightness == Brightness.dark ? 0.16 : 0.10,
          )
        : scheme.surfaceContainerLow;
    return Container(
      padding: const EdgeInsets.all(KoeSpace.s16),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(20),
          topRight: const Radius.circular(20),
          bottomLeft: Radius.circular(outgoing ? 20 : 6),
          bottomRight: Radius.circular(outgoing ? 6 : 20),
        ),
        border: borderColor != null
            ? Border.all(color: borderColor, width: 1.4)
            : (outgoing
                ? Border.all(color: scheme.primary.withValues(alpha: 0.35))
                : null),
        boxShadow: theme.brightness == Brightness.dark || outgoing
            ? null
            : const [
                BoxShadow(
                  offset: Offset(0, 6),
                  blurRadius: 18,
                  color: Color(0x0A183033),
                ),
              ],
      ),
      child: child,
    );
  }

  Widget _playRow(String? asset, String label) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(KoeRadius.chip),
      onTap: () => _play(asset),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: KoeSpace.s12,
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
            Icon(Icons.volume_up_rounded, size: 17, color: scheme.primary),
            const SizedBox(width: KoeSpace.s8),
            Flexible(
              child: Text(label, style: KoeType.label(scheme.primary)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modelStage() {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _lesson.scene,
          style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: KoeSpace.s16),
        _chatBubble(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TappableJpText(
                _lesson.model.jp,
                style: KoeType.title.copyWith(fontSize: 24, height: 1.35),
              ),
              const SizedBox(height: KoeSpace.s4),
              Text(
                _lesson.model.romaji,
                style: KoeType.body.copyWith(
                  fontSize: 13,
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _lesson.model.en,
                style: KoeType.body.copyWith(
                  fontSize: 14,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: KoeSpace.s12),
              _playRow(_lesson.model.audioPath, 'Hear it'),
              const SizedBox(height: KoeSpace.s8),
              ShadowLoopBar(
                audioAsset: _lesson.model.audioPath,
                ttsText: _lesson.model.jp,
              ),
            ],
          ),
        ),
        const SizedBox(height: KoeSpace.s12),
        Container(
          padding: const EdgeInsets.all(KoeSpace.s16),
          decoration: koeHeroSurface(brightness, scheme),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              KoeHankoStamp(
                glyph: '心',
                color: scheme.primary,
                size: 28,
              ),
              const SizedBox(width: KoeSpace.s12),
              Expanded(
                child: Text(
                  'What it is doing: ${_lesson.stance}',
                  style: KoeType.body.copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _registerStage() {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _lesson.scene,
          style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: KoeSpace.s12),
        Text(
          'Which one fits this scene?',
          style: KoeType.title.copyWith(fontSize: 19),
        ),
        const SizedBox(height: KoeSpace.s12),
        for (var i = 0; i < _lesson.registers.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: KoeSpace.s8),
            child: _registerOption(i),
          ),
        if (_pickedRegister != null) ...[
          const SizedBox(height: KoeSpace.s8),
          Container(
            padding: const EdgeInsets.all(KoeSpace.s12),
            decoration: koeSurface(
              scheme.surfaceContainerHigh.withValues(alpha: 0.7),
              Colors.transparent,
              radius: KoeRadius.field,
            ),
            child: Text(
              _pickedRegister == _lesson.answer
                  ? 'Spot on: ${_lesson.registers[_pickedRegister!].note}'
                  : 'Hint — try a softer/closer tone for this scene: ${_lesson.registers[_pickedRegister!].note}',
              style: KoeType.body.copyWith(
                fontSize: 13,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _registerOption(int index) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final register = _lesson.registers[index];
    final picked = _pickedRegister == index;
    final correct = index == _lesson.answer;
    final showState = _pickedRegister != null;
    final Color? border = !showState || !picked
        ? null
        : (correct ? scheme.primary : KoeColor.danger(brightness));

    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _pickedRegister = index);
      },
      child: _chatBubble(
        outgoing: picked && correct,
        borderColor: border,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  register.label.toUpperCase(),
                  style: KoeType.label(
                    showState && picked && !correct
                        ? KoeColor.danger(brightness)
                        : scheme.primary,
                  ),
                ),
                const Spacer(),
                if (register.audioPath != null)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 32, minHeight: 32),
                    onPressed: () => _play(register.audioPath),
                    icon: Icon(
                      Icons.volume_up_rounded,
                      size: 18,
                      color: scheme.primary,
                    ),
                    tooltip: 'Listen',
                  ),
                if (showState && picked)
                  Icon(
                    correct ? Icons.check_circle_rounded : Icons.cancel_rounded,
                    size: 18,
                    color:
                        correct ? scheme.primary : KoeColor.danger(brightness),
                  ),
              ],
            ),
            const SizedBox(height: KoeSpace.s4),
            Text(
              register.jp,
              style: KoeType.title.copyWith(fontSize: 18, height: 1.35),
            ),
            const SizedBox(height: 2),
            Text(
              register.romaji,
              style: KoeType.body.copyWith(
                fontSize: 13,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _contractStage() {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final suggestions = <String>{
      for (final pair in _lesson.contracts) pair.casual,
      for (final pair in _lesson.contracts) pair.base,
    }.toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Snap into how a friend says it casually:',
          style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: KoeSpace.s12),
        for (var i = 0; i < _lesson.contracts.length; i++) ...[
          Container(
            padding: const EdgeInsets.all(KoeSpace.s16),
            decoration: koeElevatedSurface(
              brightness,
              scheme.surfaceContainerLow,
              scheme.outline,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TEXTBOOK FORM',
                  style: KoeType.label(scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 4),
                Text(
                  _lesson.contracts[i].base,
                  style: KoeType.title.copyWith(fontSize: 18),
                ),
                const SizedBox(height: KoeSpace.s12),
                Wrap(
                  spacing: KoeSpace.s8,
                  runSpacing: KoeSpace.s8,
                  children: [
                    for (final option in suggestions)
                      ActionChip(
                        label: Text(option),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          _contracts[i].text = option;
                          _checkContracts();
                        },
                      ),
                  ],
                ),
                const SizedBox(height: KoeSpace.s12),
                TextField(
                  controller: _contracts[i],
                  decoration: InputDecoration(
                    hintText: 'or type the spoken form',
                    isDense: true,
                    suffixIcon: _contractResult[i] == null
                        ? null
                        : Icon(
                            _contractResult[i]!
                                ? Icons.check_circle_rounded
                                : Icons.close_rounded,
                            color: _contractResult[i]!
                                ? scheme.primary
                                : KoeColor.danger(brightness),
                          ),
                  ),
                  onChanged: (_) {
                    if (_contractResult[i] != null) {
                      setState(() => _contractResult[i] = null);
                    }
                  },
                ),
                if (_contractResult[i] == false) ...[
                  const SizedBox(height: KoeSpace.s8),
                  Text(
                    _lesson.contracts[i].hint,
                    style: KoeType.body.copyWith(
                      fontSize: 13,
                      color: KoeColor.danger(brightness),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: KoeSpace.s8),
        ],
      ],
    );
  }

  Widget _respondStage() {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('FRIEND SAYS', style: KoeType.label(scheme.onSurfaceVariant)),
        const SizedBox(height: KoeSpace.s8),
        _chatBubble(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TappableJpText(
                _lesson.friend.jp,
                style: KoeType.title.copyWith(fontSize: 20, height: 1.35),
              ),
              const SizedBox(height: KoeSpace.s4),
              Text(
                '${_lesson.friend.romaji}  ·  ${_lesson.friend.en}',
                style: KoeType.body.copyWith(
                  fontSize: 13,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: KoeSpace.s8),
              _playRow(_lesson.friend.audioPath, 'Play'),
            ],
          ),
        ),
        const SizedBox(height: KoeSpace.s16),
        Text(
          'Say your reply out loud, then pick the natural chat bubble:',
          style: KoeType.body.copyWith(
            fontSize: 13,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: KoeSpace.s8),
        for (var i = 0; i < _lesson.replies.length; i++) _replyOption(i),
        const SizedBox(height: KoeSpace.s8),
        Material(
          color: _saidOutLoud
              ? scheme.primary.withValues(alpha: 0.12)
              : scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(KoeRadius.field),
          clipBehavior: Clip.antiAlias,
          child: CheckboxListTile(
            value: _saidOutLoud,
            onChanged: (value) {
              HapticFeedback.selectionClick();
              setState(() => _saidOutLoud = value ?? false);
            },
            title: Text(
              'I said it out loud',
              style: KoeType.body.copyWith(
                fontWeight: FontWeight.w600,
                color: _saidOutLoud ? scheme.primary : scheme.onSurface,
              ),
            ),
            subtitle: Text(
              'Speaking activates recall 2× better than silent reading',
              style: KoeType.body.copyWith(
                fontSize: 11,
                color: KoeColor.softHighlight(brightness)
                    .withValues(alpha: 0.8),
              ),
            ),
            controlAffinity: ListTileControlAffinity.leading,
          ),
        ),
      ],
    );
  }

  Widget _replyOption(int index) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final reply = _lesson.replies[index];
    final picked = _pickedReply == index;
    final showState = _pickedReply != null;
    final Color? border = !showState || !picked
        ? null
        : (reply.natural ? scheme.primary : KoeColor.danger(brightness));

    return Padding(
      padding: const EdgeInsets.only(bottom: KoeSpace.s8),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _pickedReply = index);
        },
        child: _chatBubble(
          outgoing: true,
          borderColor: border,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  reply.jp,
                  style: KoeType.title.copyWith(fontSize: 17, height: 1.35),
                ),
              if (showState && picked) ...[
                const SizedBox(height: KoeSpace.s4),
                Text(
                  reply.note,
                  style: KoeType.body.copyWith(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _shadowStage() {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Say each rhythm chunk smoothly, then join them.',
          style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: KoeSpace.s12),
        _chatBubble(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TappableJpText(
                _lesson.model.jp,
                style: KoeType.title.copyWith(fontSize: 22, height: 1.35),
              ),
              const SizedBox(height: KoeSpace.s8),
              _playRow(_lesson.model.audioPath, 'Play the model'),
              const SizedBox(height: KoeSpace.s8),
              ShadowLoopBar(
                audioAsset: _lesson.model.audioPath,
                ttsText: _lesson.model.jp,
              ),
            ],
          ),
        ),
        const SizedBox(height: KoeSpace.s16),
        for (var i = 0; i < _lesson.chunks.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: KoeSpace.s8),
            child: Material(
              color: _chunksSaid[i]
                  ? scheme.primary.withValues(alpha: 0.12)
                  : scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(KoeRadius.field),
              clipBehavior: Clip.antiAlias,
              child: CheckboxListTile(
              value: _chunksSaid[i],
              onChanged: (value) {
                HapticFeedback.selectionClick();
                setState(() => _chunksSaid[i] = value ?? false);
              },
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                _lesson.chunks[i],
                style: KoeType.title.copyWith(fontSize: 18),
              ),
              subtitle: Text(
                'piece ${i + 1} of ${_lesson.chunks.length}',
                style: KoeType.label(scheme.onSurfaceVariant),
              ),
            ),
            ),
          ),
      ],
    );
  }

  Widget _doneStage() {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            KoeHankoStamp(
              glyph: '済',
              color: KoeColor.success(brightness),
              size: 36,
            ),
            const SizedBox(width: KoeSpace.s12),
            Expanded(
              child: Text(
                'That is the move.',
                style: KoeType.hero.copyWith(fontSize: 24),
              ),
            ),
          ],
        ),
        const SizedBox(height: KoeSpace.s12),
        Text(
          'You have the model, the register, the contraction and your own reply. '
          'Now use it in the twenty turns — that is where it becomes automatic.',
          style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: KoeSpace.s16),
        _chatBubble(
          outgoing: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TappableJpText(
                _lesson.model.jp,
                style: KoeType.title.copyWith(fontSize: 20, height: 1.35),
              ),
              const SizedBox(height: KoeSpace.s4),
              Text(
                _lesson.stance,
                style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: KoeSpace.s12),
              _playRow(_lesson.model.audioPath, 'Hear it once more'),
            ],
          ),
        ),
        const SizedBox(height: KoeSpace.s16),
        FilledButton(
          onPressed: _openTurns,
          child: const Text('Use it in 20 turns'),
        ),
      ],
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({
    required this.label,
    required this.enabled,
    required this.onPressed,
    this.secondary,
    this.onSecondary,
  });

  final String label;
  final bool enabled;
  final VoidCallback onPressed;
  final String? secondary;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton(
          onPressed: enabled ? onPressed : null,
          child: Text(label),
        ),
        if (secondary != null) ...[
          const SizedBox(height: KoeSpace.s8),
          TextButton(
            onPressed: onSecondary,
            child: Text(secondary!),
          ),
        ],
      ],
    );
  }
}
