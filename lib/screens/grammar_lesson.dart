import 'dart:math';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../data/grammar_lessons.dart';
import '../data/grammar_turns.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';
import 'grammar_turn_practice.dart';

/// Teaches one unit's form — the pattern, why it works, worked examples —
/// then makes the learner build sentences with it before using the turns.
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

class _GrammarLessonScreenState extends State<GrammarLessonScreen> {
  AudioPlayer? _player;

  int _item = 0;
  late List<String> _pool;
  final List<String> _chosen = <String>[];
  bool _wrong = false;
  bool _done = false;

  BuildItem get _current => widget.lesson.build[_item];

  @override
  void initState() {
    super.initState();
    _shufflePool();
  }

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  void _shufflePool() {
    final tokens = List<String>.of(_current.tokens);
    // Skips the correct order so the drill cannot be completed by tapping
    // left to right.
    var shuffled = List<String>.of(tokens)..shuffle(Random(_item + widget.unit.id.length));
    if (shuffled.join() == tokens.join() && shuffled.length > 1) {
      shuffled = shuffled.reversed.toList();
    }
    _pool = shuffled;
    _chosen.clear();
    _wrong = false;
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

  Future<void> _play(String asset) async {
    try {
      await _ensurePlayer().play(AssetSource(asset));
    } catch (_) {
      // A missing clip must never block the lesson.
    }
  }

  void _pick(String token) {
    setState(() {
      _wrong = false;
      _pool.remove(token);
      _chosen.add(token);
    });
  }

  void _unpick(String token) {
    setState(() {
      _wrong = false;
      _chosen.removeLast();
      _pool.add(token);
    });
  }

  void _check() {
    if (_chosen.join() == _current.answer) {
      setState(() => _wrong = false);
      if (_item == widget.lesson.build.length - 1) {
        setState(() => _done = true);
      } else {
        setState(() {
          _item += 1;
          _shufflePool();
        });
      }
    } else {
      setState(() => _wrong = true);
    }
  }

  void _retry() {
    setState(() {
      _chosen.clear();
      _shufflePool();
    });
  }

  void _startTurns() {
    Navigator.of(context).push(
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
    final scheme = Theme.of(context).colorScheme;
    return KoePage(
      eyebrow: 'GRAMMAR',
      purpose: 'Learn the pattern, then use it.',
      primary: _primaryLabel,
      onPrimary: _onPrimary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ruleCard(scheme),
          const SizedBox(height: KoeSpace.s16),
          _examplesCard(scheme),
          const SizedBox(height: KoeSpace.s16),
          _buildCard(scheme),
          const SizedBox(height: KoeSpace.s24),
        ],
      ),
    );
  }

  String? get _primaryLabel {
    if (_done) return 'Use it in conversation';
    if (_wrong) return 'Try again';
    if (_chosen.join() == _current.answer) {
      return _item == widget.lesson.build.length - 1 ? 'Finish the drill' : 'Next sentence';
    }
    return null;
  }

  void _onPrimary() {
    if (_done) {
      _startTurns();
    } else if (_wrong) {
      _retry();
    } else if (_chosen.join() == _current.answer) {
      _check();
    }
  }

  Widget _sectionLabel(String text, ColorScheme scheme) {
    return Text(text, style: KoeType.label(scheme.onSurfaceVariant));
  }

  Widget _ruleCard(ColorScheme scheme) {
    return _panel(
      scheme,
      children: [
        _sectionLabel('THE FORM', scheme),
        const SizedBox(height: KoeSpace.s8),
        Text(
          widget.lesson.form,
          style: KoeType.title.copyWith(fontSize: 24, height: 1.35),
        ),
        const SizedBox(height: KoeSpace.s12),
        Text(widget.lesson.why, style: KoeType.body.copyWith(height: 1.6)),
      ],
    );
  }

  Widget _examplesCard(ColorScheme scheme) {
    return _panel(
      scheme,
      children: [
        _sectionLabel('HEAR IT', scheme),
        const SizedBox(height: KoeSpace.s4),
        for (final example in widget.lesson.examples)
          Padding(
            padding: const EdgeInsets.only(top: KoeSpace.s12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconButton(
                  onPressed: () => _play(example.audio),
                  icon: const Icon(Icons.volume_up_outlined),
                  color: scheme.primary,
                  tooltip: 'Play the example',
                ),
                const SizedBox(width: KoeSpace.s4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        example.jp,
                        style: KoeType.title.copyWith(fontSize: 18, height: 1.5),
                      ),
                      Text(
                        example.romaji,
                        style: KoeType.body.copyWith(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        example.en,
                        style: KoeType.body.copyWith(fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildCard(ColorScheme scheme) {
    if (_done) {
      return _panel(
        scheme,
        children: [
          _sectionLabel('BUILT IT', scheme),
          const SizedBox(height: KoeSpace.s8),
          Text(
            'You can form all five lines. Now use them in real turns.',
            style: KoeType.body.copyWith(height: 1.6),
          ),
        ],
      );
    }

    final item = _current;
    return _panel(
      scheme,
      children: [
        _sectionLabel(
          'BUILD IT · ${_item + 1} / ${widget.lesson.build.length}',
          scheme,
        ),
        const SizedBox(height: KoeSpace.s8),
        Text(item.en, style: KoeType.title.copyWith(fontSize: 19)),
        const SizedBox(height: KoeSpace.s16),
        Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.all(KoeSpace.s8),
          decoration: BoxDecoration(
            border: Border.all(
              color: _wrong
                  ? scheme.error
                  : scheme.outlineVariant.withValues(alpha: 0.6),
            ),
            borderRadius: BorderRadius.circular(KoeRadius.field),
          ),
          child: _chosen.isEmpty
              ? Text(
                  'Tap the tiles in order',
                  style: KoeType.body.copyWith(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                )
              : Wrap(
                  spacing: KoeSpace.s8,
                  runSpacing: KoeSpace.s8,
                  children: [
                    for (final token in _chosen)
                      _tile(token, scheme, selected: true, onTap: () => _unpick(token)),
                  ],
                ),
        ),
        const SizedBox(height: KoeSpace.s12),
        Wrap(
          spacing: KoeSpace.s8,
          runSpacing: KoeSpace.s8,
          children: [
            for (final token in _pool)
              _tile(token, scheme, selected: false, onTap: () => _pick(token)),
          ],
        ),
        if (_wrong) ...[
          const SizedBox(height: KoeSpace.s12),
          Text(
            'Not quite. Take a tile back and try again.',
            style: KoeType.body.copyWith(fontSize: 13, color: scheme.error),
          ),
        ],
        const SizedBox(height: KoeSpace.s16),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: FilledButton(
            onPressed: _chosen.isEmpty ? null : _check,
            child: const Text('Check'),
          ),
        ),
      ],
    );
  }

  Widget _tile(String token, ColorScheme scheme, {required bool selected, required VoidCallback onTap}) {
    return Material(
      color: selected
          ? scheme.primaryContainer
          : scheme.surfaceContainerHighest.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(KoeRadius.chip),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(KoeRadius.chip),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Text(token, style: KoeType.body.copyWith(fontSize: 16)),
        ),
      ),
    );
  }

  Widget _panel(ColorScheme scheme, {required List<Widget> children}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(KoeSpace.s16),
      decoration: koeSurface(scheme.surface, scheme.outlineVariant.withValues(alpha: 0.5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }
}
