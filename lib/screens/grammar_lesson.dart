import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../data/grammar_lessons.dart';
import '../data/grammar_turns.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';
import 'grammar_turn_practice.dart';

/// Teaches one speech move the way the research says it sticks: show the model
/// and what its stance is doing, make the learner choose the register, contract
/// the base form, respond with their own line, then shadow the model — before
/// the unit's twenty turns become the spaced stage.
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
  late final List<TextEditingController> _contracts =
      List.generate(widget.lesson.contracts.length, (_) => TextEditingController());
  late final List<bool?> _contractResult =
      List<bool?>.filled(widget.lesson.contracts.length, null);
  int? _pickedReply;
  bool _saidOutLoud = false;
  late final List<bool> _chunksSaid = List<bool>.filled(widget.lesson.chunks.length, false);

  GrammarLesson get _lesson => widget.lesson;

  @override
  void dispose() {
    _player?.dispose();
    for (final controller in _contracts) {
      controller.dispose();
    }
    super.dispose();
  }

  AudioPlayer _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;
    final created = AudioPlayer();
    created.setReleaseMode(ReleaseMode.stop);
    created.setPlayerMode(PlayerMode.lowLatency);
    _player = created;
    return created;
  }

  Future<void> _play(String? asset) async {
    if (asset == null) return;
    try {
      await _ensurePlayer().play(AssetSource(asset));
    } catch (_) {
      // A missing clip must never block the lesson.
    }
  }

  void _advance() {
    final stages = _Stage.values;
    final index = stages.indexOf(_stage);
    if (index < stages.length - 1) setState(() => _stage = stages[index + 1]);
  }

  void _back() {
    final stages = _Stage.values;
    final index = stages.indexOf(_stage);
    if (index > 0) {
      setState(() => _stage = stages[index - 1]);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  bool _contractsCorrect() => _contractResult.every((r) => r == true);

  void _checkContracts() {
    setState(() {
      for (var i = 0; i < _lesson.contracts.length; i++) {
        _contractResult[i] =
            _normalise(_contracts[i].text) == _normalise(_lesson.contracts[i].casual);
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
      purpose: 'One move, then use it.',
      progress: (index + 1, _Stage.values.length),
      scroll: false,
      onEnd: _back,
      footer: isLast ? null : _Footer(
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

  Widget _card({required Widget child}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(KoeSpace.s16),
      decoration: koeElevatedSurface(
        theme.brightness,
        scheme.surfaceContainerLow,
        scheme.outline,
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
          scheme.primary.withValues(alpha: 0.12),
          scheme.primary.withValues(alpha: 0.35),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(_lesson.scene, style: KoeType.body.copyWith(color: scheme.onSurfaceVariant)),
        const SizedBox(height: KoeSpace.s16),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_lesson.model.jp, style: KoeType.title.copyWith(fontSize: 24, height: 1.35)),
              const SizedBox(height: KoeSpace.s4),
              Text(_lesson.model.romaji,
                  style: KoeType.body.copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: KoeSpace.s4),
              Text(_lesson.model.en, style: KoeType.body.copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: KoeSpace.s12),
              _playRow(_lesson.model.audioPath, 'Hear it'),
            ],
          ),
        ),
        const SizedBox(height: KoeSpace.s12),
        Container(
          padding: const EdgeInsets.all(KoeSpace.s12),
          decoration: koeSurface(scheme.primaryContainer, scheme.primary.withValues(alpha: 0.25)),
          child: Text(
            'What it is doing: ${_lesson.stance}',
            style: KoeType.body.copyWith(color: scheme.onPrimaryContainer),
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
        Text(_lesson.scene, style: KoeType.body.copyWith(color: scheme.onSurfaceVariant)),
        const SizedBox(height: KoeSpace.s12),
        Text('Which one fits this scene?', style: KoeType.title.copyWith(fontSize: 18)),
        const SizedBox(height: KoeSpace.s12),
        for (var i = 0; i < _lesson.registers.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: KoeSpace.s8),
            child: _registerOption(i),
          ),
        if (_pickedRegister != null) ...[
          const SizedBox(height: KoeSpace.s8),
          Text(
            _lesson.registers[_pickedRegister!].note,
            style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ],
    );
  }

  Widget _registerOption(int index) {
    final scheme = Theme.of(context).colorScheme;
    final register = _lesson.registers[index];
    final picked = _pickedRegister == index;
    final correct = index == _lesson.answer;
    final showState = _pickedRegister != null;
    final border = !showState || !picked
        ? scheme.outlineVariant
        : (correct ? scheme.primary : scheme.error);
    return InkWell(
      onTap: () => setState(() => _pickedRegister = index),
      child: Container(
        padding: const EdgeInsets.all(KoeSpace.s12),
        decoration: koeSurface(scheme.surface, border),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(register.label.toUpperCase(),
                    style: KoeType.label(showState && picked && !correct
                        ? scheme.error
                        : scheme.onSurfaceVariant)),
                const Spacer(),
                if (showState && picked)
                  Icon(correct ? Icons.check_circle_outline : Icons.cancel_outlined,
                      size: 18, color: correct ? scheme.primary : scheme.error),
              ],
            ),
            const SizedBox(height: KoeSpace.s4),
            Text(register.jp, style: KoeType.title.copyWith(fontSize: 18, height: 1.35)),
            const SizedBox(height: KoeSpace.s4),
            Text(register.romaji,
                style: KoeType.body.copyWith(color: scheme.onSurfaceVariant)),
            if (showState && picked) ...[
              const SizedBox(height: KoeSpace.s4),
              Text(register.note, style: KoeType.body.copyWith(color: scheme.onSurfaceVariant)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _contractStage() {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Say the same thing the way a friend would.',
          style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: KoeSpace.s12),
        for (var i = 0; i < _lesson.contracts.length; i++) ...[
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_lesson.contracts[i].base,
                    style: KoeType.body.copyWith(color: scheme.onSurfaceVariant)),
                const SizedBox(height: KoeSpace.s8),
                TextField(
                  controller: _contracts[i],
                  decoration: InputDecoration(
                    hintText: 'the spoken form',
                    isDense: true,
                    suffixIcon: _contractResult[i] == null
                        ? null
                        : Icon(
                            _contractResult[i]! ? Icons.check : Icons.close,
                            color: _contractResult[i]! ? scheme.primary : scheme.error,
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
                  Text(_lesson.contracts[i].hint,
                      style: KoeType.body.copyWith(color: scheme.error)),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('They say:', style: KoeType.label(scheme.onSurfaceVariant)),
        const SizedBox(height: KoeSpace.s4),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_lesson.friend.jp, style: KoeType.title.copyWith(fontSize: 20, height: 1.35)),
              const SizedBox(height: KoeSpace.s4),
              Text('${_lesson.friend.romaji}  ·  ${_lesson.friend.en}',
                  style: KoeType.body.copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: KoeSpace.s8),
              _playRow(_lesson.friend.audioPath, 'Play'),
            ],
          ),
        ),
        const SizedBox(height: KoeSpace.s16),
        Text('Say your reply out loud, then pick the one that sounds most natural.',
            style: KoeType.body.copyWith(color: scheme.onSurfaceVariant)),
        const SizedBox(height: KoeSpace.s8),
        for (var i = 0; i < _lesson.replies.length; i++) _replyOption(i),
        const SizedBox(height: KoeSpace.s8),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _saidOutLoud,
          onChanged: (value) => setState(() => _saidOutLoud = value ?? false),
          title: Text('I said it out loud', style: KoeType.body),
          controlAffinity: ListTileControlAffinity.leading,
        ),
      ],
    );
  }

  Widget _replyOption(int index) {
    final scheme = Theme.of(context).colorScheme;
    final reply = _lesson.replies[index];
    final picked = _pickedReply == index;
    final showState = _pickedReply != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: KoeSpace.s8),
      child: InkWell(
        onTap: () => setState(() => _pickedReply = index),
        child: Container(
          padding: const EdgeInsets.all(KoeSpace.s12),
          decoration: koeSurface(
            scheme.surface,
            !showState || !picked
                ? scheme.outlineVariant
                : (reply.natural ? scheme.primary : scheme.error),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(reply.jp, style: KoeType.title.copyWith(fontSize: 17, height: 1.35)),
              if (showState && picked) ...[
                const SizedBox(height: KoeSpace.s4),
                Text(reply.note, style: KoeType.body.copyWith(color: scheme.onSurfaceVariant)),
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
          'Say each piece until it is smooth, then join them.',
          style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: KoeSpace.s12),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_lesson.model.jp, style: KoeType.title.copyWith(fontSize: 22, height: 1.35)),
              const SizedBox(height: KoeSpace.s8),
              _playRow(_lesson.model.audioPath, 'Play the model'),
            ],
          ),
        ),
        const SizedBox(height: KoeSpace.s16),
        for (var i = 0; i < _lesson.chunks.length; i++)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _chunksSaid[i],
            onChanged: (value) => setState(() => _chunksSaid[i] = value ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(_lesson.chunks[i],
                style: KoeType.title.copyWith(fontSize: 18)),
            subtitle: Text('piece ${i + 1} of ${_lesson.chunks.length}',
                style: KoeType.label(scheme.onSurfaceVariant)),
          ),
      ],
    );
  }

  Widget _doneStage() {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('That is the move.', style: KoeType.title.copyWith(fontSize: 22)),
        const SizedBox(height: KoeSpace.s8),
        Text(
          'You have the model, the register, the contraction and your own reply. '
          'Now use it in the twenty turns — that is where it becomes automatic.',
          style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: KoeSpace.s16),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_lesson.model.jp, style: KoeType.title.copyWith(fontSize: 20, height: 1.35)),
              const SizedBox(height: KoeSpace.s4),
              Text(_lesson.stance,
                  style: KoeType.body.copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: KoeSpace.s8),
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
