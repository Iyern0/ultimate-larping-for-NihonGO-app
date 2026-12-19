import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/dictionary_db.dart';
import '../data/kana.dart';
import '../theme.dart';
import '../ui/kana_draw_pad.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';

enum _KanaMode { draw, quiz, chart }

/// Anytime Kana Lab: switch Hiragana/Katakana, trace guided KanjiVG strokes,
/// quiz recognition, or browse the 46-glyph chart.
class KanaLabScreen extends StatefulWidget {
  const KanaLabScreen({
    super.key,
    this.initialScript = 'hiragana',
    this.topBanner,
    this.embedded = false,
  });

  final String initialScript;
  final Widget? topBanner;
  final bool embedded;

  @override
  State<KanaLabScreen> createState() => _KanaLabScreenState();
}

class _KanaLabScreenState extends State<KanaLabScreen> {
  final _random = math.Random();
  late String _script;
  _KanaMode _mode = _KanaMode.draw;
  int _index = 0;
  Map<String, List<String>> _strokes = const {};
  int _mastered = 0;
  int _total = 92;

  // Quiz state
  late List<KanaCard> _quizChoices;
  String? _pickedId;
  int _quizStreak = 0;

  List<KanaCard> get _cards => kanaByScript[_script] ?? hiragana;
  KanaCard get _current => _cards[_index.clamp(0, _cards.length - 1)];

  @override
  void initState() {
    super.initState();
    _script = widget.initialScript;
    _buildQuizChoices();
    _load();
  }

  Future<void> _load() async {
    try {
      await AppDatabase.instance.seedKana(
        hiragana.map((c) => c.id),
        'hiragana',
      );
      await AppDatabase.instance.seedKana(
        katakana.map((c) => c.id),
        'katakana',
      );
      final mastery = await AppDatabase.instance.totalKanaMastery();
      Map<String, List<String>> strokes = const {};
      try {
        strokes = await DictionaryDatabase.instance.allKanaStrokes();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _strokes = strokes;
        _mastered = mastery.mastered;
        _total = mastery.total;
      });
    } catch (_) {}
  }

  void _buildQuizChoices() {
    if (_cards.isEmpty) {
      _quizChoices = const [];
      _pickedId = null;
      return;
    }
    final safeIdx = _index.clamp(0, _cards.length - 1);
    final pool = List<KanaCard>.from(_cards)..removeAt(safeIdx);
    pool.shuffle(_random);
    _quizChoices = [_current, ...pool.take(3)]..shuffle(_random);
    _pickedId = null;
  }

  void _selectScript(String script) {
    if (script == _script) return;
    setState(() {
      _script = script;
      _index = 0;
      _buildQuizChoices();
    });
  }

  void _nextChar([int delta = 1]) {
    setState(() {
      _index = (_index + delta + _cards.length) % _cards.length;
      _buildQuizChoices();
    });
  }

  Future<void> _answerQuiz(KanaCard choice) async {
    if (_pickedId != null) return;
    final correct = choice.id == _current.id;
    setState(() {
      _pickedId = choice.id;
      _quizStreak = correct ? _quizStreak + 1 : 0;
    });
    try {
      await AppDatabase.instance.recordKana(_current.id, correct: correct);
      final mastery = await AppDatabase.instance.totalKanaMastery();
      if (mounted) {
        setState(() {
          _mastered = mastery.mastered;
          _total = mastery.total;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;

    return KoePage(
      eyebrow: 'KANA LAB · $_mastered / $_total MASTERED',
      jpMark: 'あ',
      topBanner: widget.topBanner,
      purpose: 'Trace strokes, quiz recognition, or inspect the full chart.',
      onEnd: widget.embedded ? null : () => Navigator.of(context).pop(true),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Script + Mode switches
          Row(
            children: [
              Expanded(
                child: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'hiragana', label: Text('Hiragana')),
                    ButtonSegment(value: 'katakana', label: Text('Katakana')),
                  ],
                  selected: {_script},
                  onSelectionChanged: (s) => _selectScript(s.first),
                ),
              ),
            ],
          ),
          const SizedBox(height: KoeSpace.s8),
          SegmentedButton<_KanaMode>(
            segments: const [
              ButtonSegment(value: _KanaMode.draw, label: Text('Draw')),
              ButtonSegment(value: _KanaMode.quiz, label: Text('Quiz')),
              ButtonSegment(value: _KanaMode.chart, label: Text('Chart')),
            ],
            selected: {_mode},
            onSelectionChanged: (m) => setState(() {
              _mode = m.first;
              if (_mode == _KanaMode.quiz) _buildQuizChoices();
            }),
          ),
          const SizedBox(height: KoeSpace.s16),
          if (_mode == _KanaMode.draw) ...[
            Row(
              children: [
                IconButton(
                  onPressed: () => _nextChar(-1),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        '${_current.glyph}  ·  "${_current.romaji}"',
                        textAlign: TextAlign.center,
                        style: KoeType.title.copyWith(fontSize: 24),
                      ),
                      Text(
                        '${_index + 1} of ${_cards.length}',
                        style: KoeType.number.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => _nextChar(1),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            const SizedBox(height: KoeSpace.s12),
            KanaDrawPad(
              glyph: _current.glyph,
              strokePaths: _strokes[_current.glyph] ?? const [],
            ),
            const SizedBox(height: KoeSpace.s12),
            FilledButton.icon(
              onPressed: () => _nextChar(1),
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              label: const Text('Next character'),
            ),
          ] else if (_mode == _KanaMode.quiz) ...[
            Container(
              padding: const EdgeInsets.all(KoeSpace.s24),
              decoration: koeElevatedSurface(
                brightness,
                scheme.surfaceContainerLow,
                scheme.outline,
                radius: KoeRadius.card,
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'WHICH SOUND IS THIS?',
                        style: KoeType.label(scheme.onSurfaceVariant),
                      ),
                      Text(
                        'Streak $_quizStreak',
                        style: KoeType.number.copyWith(color: scheme.primary),
                      ),
                    ],
                  ),
                  const SizedBox(height: KoeSpace.s16),
                  Text(
                    _current.glyph,
                    style: KoeType.display.copyWith(fontSize: 96),
                  ),
                  const SizedBox(height: KoeSpace.s24),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: KoeSpace.s8,
                    crossAxisSpacing: KoeSpace.s8,
                    childAspectRatio: 2.3,
                    children: [
                      for (final choice in _quizChoices)
                        _QuizOptionButton(
                          label: choice.romaji,
                          picked: _pickedId != null,
                          isThisPicked: _pickedId == choice.id,
                          isCorrect: choice.id == _current.id,
                          successColor: KoeColor.success(brightness),
                          dangerColor: KoeColor.danger(brightness),
                          onTap: () => _answerQuiz(choice),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (_pickedId != null) ...[
              const SizedBox(height: KoeSpace.s12),
              FilledButton(
                onPressed: () => _nextChar(1),
                child: const Text('Next question'),
              ),
            ],
          ] else ...[
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 5,
                mainAxisSpacing: KoeSpace.s8,
                crossAxisSpacing: KoeSpace.s8,
                childAspectRatio: 0.95,
              ),
              itemCount: _cards.length,
              itemBuilder: (context, i) {
                final item = _cards[i];
                final selected = i == _index;
                return InkWell(
                  borderRadius: BorderRadius.circular(KoeRadius.field),
                  onTap: () => setState(() {
                    _index = i;
                    _mode = _KanaMode.draw;
                  }),
                  child: Container(
                    decoration: koeSurface(
                      selected
                          ? scheme.primary.withValues(alpha: 0.16)
                          : scheme.surfaceContainerLow,
                      selected ? scheme.primary : scheme.outline,
                      radius: KoeRadius.field,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          item.glyph,
                          style: KoeType.title.copyWith(fontSize: 22),
                        ),
                        Text(
                          item.romaji,
                          style: KoeType.number.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _QuizOptionButton extends StatelessWidget {
  const _QuizOptionButton({
    required this.label,
    required this.picked,
    required this.isThisPicked,
    required this.isCorrect,
    required this.successColor,
    required this.dangerColor,
    required this.onTap,
  });

  final String label;
  final bool picked;
  final bool isThisPicked;
  final bool isCorrect;
  final Color successColor;
  final Color dangerColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Color border = scheme.outline;
    Color bg = scheme.surfaceContainerHighest;
    Color fg = scheme.onSurface;

    if (picked) {
      if (isCorrect) {
        border = successColor;
        bg = successColor.withValues(alpha: 0.18);
        fg = successColor;
      } else if (isThisPicked) {
        border = dangerColor;
        bg = dangerColor.withValues(alpha: 0.18);
        fg = dangerColor;
      }
    }

    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KoeRadius.field),
        side: BorderSide(color: border, width: 1.2),
      ),
      child: InkWell(
        onTap: picked ? null : onTap,
        borderRadius: BorderRadius.circular(KoeRadius.field),
        child: Center(
          child: Text(
            label,
            style: KoeType.title.copyWith(fontSize: 18, color: fg),
          ),
        ),
      ),
    );
  }
}
