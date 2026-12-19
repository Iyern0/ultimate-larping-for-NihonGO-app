import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/dictionary_db.dart';
import '../services/conjugation.dart';
import '../services/tts.dart';
import '../theme.dart';
import '../ui/koe_craft.dart';
import '../ui/page.dart';
import '../ui/tappable_jp_text.dart';
import '../ui/tokens.dart';
import '../ui/word_detail_sheet.dart';

enum _SprintState { setup, running, done }

typedef _SprintCard = ({
  ConjugationEntry entry,
  ConjugationTarget target,
  ConjugationResult result,
});

/// 60-second Reflex Conjugation Sprint (F2): builds instant spoken muscle memory
/// for Japanese verbs, adjectives, and casual contractions (~てる, ~ちゃう, ~とく, ~なきゃ).
class ConjugationSprintScreen extends StatefulWidget {
  const ConjugationSprintScreen({super.key, this.random});

  final math.Random? random;

  @override
  State<ConjugationSprintScreen> createState() =>
      _ConjugationSprintScreenState();
}

class _ConjugationSprintScreenState extends State<ConjugationSprintScreen> {
  static const _sprintSeconds = 60;

  late final math.Random _rng = widget.random ?? math.Random();
  _SprintState _state = _SprintState.setup;
  ConjugationGroup _group = ConjugationGroup.all;
  bool _timed = true;

  Timer? _timer;
  int _secondsLeft = _sprintSeconds;
  bool _revealed = false;
  late _SprintCard _current;

  int _got = 0;
  int _missed = 0;
  int _streak = 0;
  int _bestStreak = 0;
  final List<_SprintCard> _missedItems = [];

  @override
  void initState() {
    super.initState();
    _current = _drawCard();
  }

  @override
  void dispose() {
    _timer?.cancel();
    TtsService.instance.stop();
    super.dispose();
  }

  List<ConjugationTarget> _eligibleTargets(VerbClass wordClass) {
    return [
      for (final t in ConjugationTarget.values)
        if (ConjugationEngine.supportsTarget(wordClass, t) &&
            (_group == ConjugationGroup.all || t.group == _group))
          t,
    ];
  }

  _SprintCard _drawCard() {
    final validEntries = [
      for (final e in conjugationSprintPool)
        if (_eligibleTargets(e.wordClass).isNotEmpty) e,
    ];
    final pool = validEntries.isEmpty ? conjugationSprintPool : validEntries;
    final entry = pool[_rng.nextInt(pool.length)];
    final targets = _eligibleTargets(entry.wordClass);
    final target = targets.isNotEmpty
        ? targets[_rng.nextInt(targets.length)]
        : ConjugationTarget.casualPast;
    final result = ConjugationEngine.conjugate(entry, target);
    return (entry: entry, target: target, result: result);
  }

  void _startSprint() {
    _timer?.cancel();
    HapticFeedback.lightImpact();
    setState(() {
      _state = _SprintState.running;
      _secondsLeft = _sprintSeconds;
      _got = 0;
      _missed = 0;
      _streak = 0;
      _bestStreak = 0;
      _missedItems.clear();
      _revealed = false;
      _current = _drawCard();
    });
    if (_timed) {
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) {
          t.cancel();
          return;
        }
        if (_secondsLeft <= 1) {
          t.cancel();
          setState(() {
            _secondsLeft = 0;
            _state = _SprintState.done;
          });
        } else {
          setState(() => _secondsLeft--);
        }
      });
    }
  }

  void _reveal() {
    if (_revealed) return;
    HapticFeedback.selectionClick();
    setState(() => _revealed = true);
    TtsService.instance.speak(_current.result.kanji);
  }

  void _grade(bool gotIt) {
    HapticFeedback.selectionClick();
    setState(() {
      if (gotIt) {
        _got++;
        _streak++;
        if (_streak > _bestStreak) _bestStreak = _streak;
      } else {
        _missed++;
        _streak = 0;
        if (!_missedItems.any(
          (m) =>
              m.entry.kanji == _current.entry.kanji &&
              m.target == _current.target,
        )) {
          _missedItems.add(_current);
        }
      }
      _revealed = false;
      _current = _drawCard();
    });
  }

  void _finishEarly() {
    _timer?.cancel();
    setState(() => _state = _SprintState.done);
  }

  Future<void> _openWordSheet(ConjugationEntry entry) async {
    final hit = await DictionaryDatabase.instance.lookupSurface(entry.kanji);
    if (!mounted) return;
    if (hit != null) {
      await showWordDetailSheet(context, word: hit.word);
    } else {
      final kanji = DictionaryDatabase.extractKanji(entry.kanji);
      if (kanji.isNotEmpty) {
        await showWordDetailSheet(context, kanjiChar: kanji.first);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;

    return KoePage(
      eyebrow: 'REFLEX SPRINT',
      jpMark: '瞬',
      purpose: switch (_state) {
        _SprintState.setup =>
          'Say the conjugated Japanese out loud before revealing.',
        _SprintState.running =>
          'Say it out loud, then reveal to hear natural spoken Japanese.',
        _SprintState.done =>
          'Fast reflex reps turn grammar rules into muscle memory.',
      },
      onEnd: () => Navigator.of(context).pop(),
      actions: _state == _SprintState.running
          ? [
              TextButton(
                onPressed: _finishEarly,
                child: const Text('Finish'),
              ),
            ]
          : null,
      primary: switch (_state) {
        _SprintState.setup => 'Start Sprint',
        _SprintState.running => _revealed ? null : 'Reveal answer',
        _SprintState.done => 'Sprint Again',
      },
      onPrimary: switch (_state) {
        _SprintState.setup => _startSprint,
        _SprintState.running => _revealed ? null : _reveal,
        _SprintState.done => _startSprint,
      },
      footer: _state == _SprintState.running && _revealed
          ? Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _grade(false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: KoeColor.vermilion(brightness),
                      side: BorderSide(
                        color: KoeColor.vermilion(brightness)
                            .withValues(alpha: 0.6),
                      ),
                    ),
                    child: const Text('Missed'),
                  ),
                ),
                const SizedBox(width: KoeSpace.s12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => _grade(true),
                    child: const Text('Got it!'),
                  ),
                ),
              ],
            )
          : null,
      scroll: true,
      child: switch (_state) {
        _SprintState.setup => _setupBody(scheme, brightness),
        _SprintState.running => _runningBody(scheme, brightness),
        _SprintState.done => _doneBody(scheme, brightness),
      },
    );
  }

  Widget _setupBody(ColorScheme scheme, Brightness brightness) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(KoeSpace.s24),
          decoration: koeHeroSurface(brightness, scheme),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('SPOKEN FOCUS', style: KoeType.label(scheme.primary)),
              const SizedBox(height: KoeSpace.s8),
              Wrap(
                spacing: KoeSpace.s8,
                runSpacing: KoeSpace.s8,
                children: [
                  for (final g in ConjugationGroup.values)
                    ChoiceChip(
                      label: Text(g.label),
                      selected: _group == g,
                      onSelected: (_) => setState(() => _group = g),
                    ),
                ],
              ),
              const SizedBox(height: KoeSpace.s16),
              Text('PACING', style: KoeType.label(scheme.primary)),
              const SizedBox(height: KoeSpace.s8),
              Wrap(
                spacing: KoeSpace.s8,
                runSpacing: KoeSpace.s8,
                children: [
                  ChoiceChip(
                    label: const Text('60s Sprint'),
                    selected: _timed,
                    onSelected: (_) => setState(() => _timed = true),
                  ),
                  ChoiceChip(
                    label: const Text('Untimed'),
                    selected: !_timed,
                    onSelected: (_) => setState(() => _timed = false),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: KoeSpace.s16),
        Container(
          padding: const EdgeInsets.all(KoeSpace.s16),
          decoration: koeElevatedSurface(
            brightness,
            scheme.surfaceContainerLow,
            scheme.outline,
            radius: KoeRadius.field,
          ),
          child: Text(
            'Includes ${conjugationSprintPool.length} everyday verbs & adjectives across '
            'casual contractions (~てる, ~ちゃう, ~ちゃった, ~とく, ~なきゃ), past/negative, and polite forms.',
            style: KoeType.body.copyWith(
              fontSize: 13,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  Widget _runningBody(ColorScheme scheme, Brightness brightness) {
    final pct = _timed ? (_secondsLeft / _sprintSeconds).clamp(0.0, 1.0) : 1.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: KoeSpace.s8,
          runSpacing: KoeSpace.s8,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: koeSurface(
                scheme.primary.withValues(alpha: 0.14),
                Colors.transparent,
                radius: KoeRadius.chip,
              ),
              child: Text(
                _timed ? '${_secondsLeft}s' : 'Untimed',
                style: KoeType.number.copyWith(color: scheme.primary),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: koeSurface(
                scheme.surfaceContainerHigh,
                Colors.transparent,
                radius: KoeRadius.chip,
              ),
              child: Text(
                '✓ $_got  ·  Streak $_streak',
                style: KoeType.number.copyWith(color: scheme.onSurface),
              ),
            ),
          ],
        ),
        if (_timed) ...[
          const SizedBox(height: KoeSpace.s8),
          KoeProgressBar(value: pct, height: 6),
        ],
        const SizedBox(height: KoeSpace.s16),
        KoeStackedCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: koeSurface(
                  KoeColor.gold(brightness).withValues(alpha: 0.18),
                  Colors.transparent,
                  radius: KoeRadius.chip,
                ),
                child: Text(
                  _current.target.cue,
                  textAlign: TextAlign.center,
                  style: KoeType.label(KoeColor.gold(brightness)),
                ),
              ),
              const SizedBox(height: KoeSpace.s16),
              TappableJpText(
                _current.entry.furigana,
                textAlign: TextAlign.center,
                style: KoeType.display.copyWith(fontSize: 38),
              ),
              const SizedBox(height: KoeSpace.s4),
              Text(
                '${_current.entry.meaning}  ·  ${_current.entry.wordClass.label}',
                textAlign: TextAlign.center,
                style: KoeType.body.copyWith(
                  fontSize: 13,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (_revealed) ...[
                const SizedBox(height: KoeSpace.s16),
                const Divider(height: 1),
                const SizedBox(height: KoeSpace.s16),
                TappableJpText(
                  _current.result.kanji,
                  textAlign: TextAlign.center,
                  style: KoeType.title.copyWith(
                    fontSize: 28,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(height: KoeSpace.s4),
                Text(
                  '${_current.result.reading}  ·  ${_current.result.romaji}',
                  textAlign: TextAlign.center,
                  style: KoeType.body.copyWith(
                    fontSize: 14,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: KoeSpace.s8),
                Text(
                  _current.result.ruleHint,
                  textAlign: TextAlign.center,
                  style: KoeType.body.copyWith(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: KoeSpace.s12),
                OutlinedButton.icon(
                  onPressed: () => TtsService.instance.speak(
                    _current.result.kanji,
                  ),
                  icon: const Icon(Icons.volume_up_rounded, size: 18),
                  label: const Text('Hear again'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _doneBody(ColorScheme scheme, Brightness brightness) {
    final total = _got + _missed;
    final acc = total == 0 ? 100 : ((_got / total) * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(KoeSpace.s24),
          decoration: koeHeroSurface(brightness, scheme),
          child: Column(
            children: [
              Text(
                '$_got / $total',
                style: KoeType.display.copyWith(
                  fontSize: 40,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(height: KoeSpace.s4),
              Text(
                '$acc% accuracy  ·  Best streak $_bestStreak',
                style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        if (_missedItems.isNotEmpty) ...[
          const SizedBox(height: KoeSpace.s24),
          Text(
            'REVIEW THESE FORMS',
            style: KoeType.label(scheme.onSurfaceVariant),
          ),
          const SizedBox(height: KoeSpace.s8),
          for (final item in _missedItems)
            Padding(
              padding: const EdgeInsets.only(bottom: KoeSpace.s8),
              child: InkWell(
                borderRadius: BorderRadius.circular(KoeRadius.field),
                onTap: () => _openWordSheet(item.entry),
                child: Container(
                  padding: const EdgeInsets.all(KoeSpace.s12),
                  decoration: koeElevatedSurface(
                    brightness,
                    scheme.surfaceContainerLow,
                    scheme.outline,
                    radius: KoeRadius.field,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${item.entry.kanji} → ${item.result.kanji}',
                              style: KoeType.title.copyWith(fontSize: 17),
                            ),
                            Text(
                              '${item.target.shortTag} · ${item.result.romaji}',
                              style: KoeType.body.copyWith(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Listen',
                        onPressed: () =>
                            TtsService.instance.speak(item.result.kanji),
                        icon: const Icon(Icons.volume_up_rounded, size: 20),
                        color: scheme.primary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }
}
