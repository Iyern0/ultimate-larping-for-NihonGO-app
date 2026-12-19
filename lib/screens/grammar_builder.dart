import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/grammar_patterns.dart';
import '../theme.dart';
import '../ui/furigana.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';

/// 3-step interactive builder for one [GrammarPattern]:
/// Step 1: Rule & formula -> Step 2: Word-Tile Sentence Assembly & Blank ->
/// Step 3: Speak one own sentence out loud.
class GrammarBuilderScreen extends StatefulWidget {
  const GrammarBuilderScreen({super.key, required this.pattern});

  final GrammarPattern pattern;

  @override
  State<GrammarBuilderScreen> createState() => _GrammarBuilderScreenState();
}

class _GrammarBuilderScreenState extends State<GrammarBuilderScreen> {
  final _random = math.Random();
  int _step = 0; // 0=Rule, 1=Tile0, 2=Tile1, 3=Blank, 4=Speak

  // Tile exercise state
  late List<String> _bank;
  final List<int> _chosenIndices = [];
  bool _tileChecked = false;
  bool _tileCorrect = false;

  // Blank exercise state
  int? _blankPicked;

  @override
  void initState() {
    super.initState();
    _prepareStep();
  }

  TileExercise? get _currentTile {
    if (_step == 1 && widget.pattern.tiles.isNotEmpty) {
      return widget.pattern.tiles[0];
    }
    if (_step == 2 && widget.pattern.tiles.length > 1) {
      return widget.pattern.tiles[1];
    }
    return null;
  }

  void _prepareStep() {
    _chosenIndices.clear();
    _tileChecked = false;
    _tileCorrect = false;
    _blankPicked = null;

    final tile = _currentTile;
    if (tile != null) {
      _bank = [...tile.correctTiles, ...tile.distractors]..shuffle(_random);
    } else {
      _bank = const [];
    }
  }

  void _advance() {
    if (_step == 1 && widget.pattern.tiles.length < 2) {
      setState(() {
        _step = 3;
        _prepareStep();
      });
      return;
    }
    if (_step < 4) {
      setState(() {
        _step++;
        _prepareStep();
      });
    } else {
      _complete();
    }
  }

  Future<void> _complete() async {
    try {
      await AppDatabase.instance.markGrammarCompleted(
        widget.pattern.id,
        widget.pattern.tier.name,
      );
    } catch (_) {}
    if (mounted) Navigator.of(context).pop(true);
  }

  void _checkTiles() {
    final tile = _currentTile;
    if (tile == null) return;
    final built = [for (final idx in _chosenIndices) _bank[idx]];
    final ok = built.length == tile.correctTiles.length &&
        List.generate(built.length, (i) => built[i] == tile.correctTiles[i])
            .every((e) => e);
    setState(() {
      _tileChecked = true;
      _tileCorrect = ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final p = widget.pattern;

    final String primaryLabel;
    final VoidCallback? onPrimary;
    Widget? secondary;

    if (_step == 0) {
      primaryLabel = 'Start building';
      onPrimary = _advance;
    } else if (_step == 1 || _step == 2) {
      if (!_tileChecked || !_tileCorrect) {
        primaryLabel = _tileChecked ? 'Try again' : 'Check sentence';
        onPrimary = _chosenIndices.isEmpty
            ? null
            : (_tileChecked
                ? () => setState(() {
                      _chosenIndices.clear();
                      _tileChecked = false;
                    })
                : _checkTiles);
        if (_tileChecked && !_tileCorrect) {
          secondary = OutlinedButton(
            onPressed: _advance,
            child: const Text('Skip to next'),
          );
        }
      } else {
        primaryLabel = 'Continue';
        onPrimary = _advance;
      }
    } else if (_step == 3) {
      primaryLabel = _blankPicked == null ? 'Pick an answer above' : 'Next: Say it out loud';
      onPrimary = _blankPicked == null ? null : _advance;
    } else {
      primaryLabel = 'I said it — mark complete';
      onPrimary = _complete;
      secondary = OutlinedButton.icon(
        onPressed: () async {
          final sample = p.tiles.isNotEmpty
              ? p.tiles.first.correctTiles.join(' ')
              : p.formula;
          final cue = p.tiles.isNotEmpty
              ? p.tiles.first.englishCue
              : p.plainRule;
          final res = await AppDatabase.instance.addCustomCard(
            front: sample,
            back: '$sample\n---\n${p.title}\n$cue\n${p.formula}',
          );
          if (!context.mounted) return;
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  res.alreadyExisted
                      ? 'Already in My Speaking Deck'
                      : 'Saved pattern to My Speaking Deck',
                ),
              ),
            );
        },
        icon: const Icon(Icons.playlist_add_rounded, size: 18),
        label: const Text('+ Save pattern to My Deck'),
      );
    }

    return KoePage(
      eyebrow: p.tier.label.toUpperCase(),
      purpose: p.title,
      progress: (_step + 1, 5),
      onEnd: () => Navigator.of(context).pop(false),
      primary: primaryLabel,
      onPrimary: onPrimary,
      secondary: secondary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_step == 0) _buildRuleStep(context, p),
          if ((_step == 1 || _step == 2) && _currentTile != null)
            _buildTileStep(context, _currentTile!, brightness),
          if (_step == 3) _buildBlankStep(context, p.blank, brightness),
          if (_step == 4) _buildSpeakStep(context, p, scheme),
        ],
      ),
    );
  }

  Widget _buildRuleStep(BuildContext context, GrammarPattern p) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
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
          Text('FORMULA', style: KoeType.label(scheme.primary)),
          const SizedBox(height: KoeSpace.s8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(KoeSpace.s16),
            decoration: koeSurface(
              scheme.surfaceContainerHighest,
              scheme.outline,
              radius: KoeRadius.field,
            ),
            child: Text(
              p.formula,
              style: KoeType.title.copyWith(
                fontSize: 19,
                color: KoeColor.softHighlight(brightness),
              ),
            ),
          ),
          const SizedBox(height: KoeSpace.s16),
          Text('HOW IT WORKS', style: KoeType.label(scheme.onSurfaceVariant)),
          const SizedBox(height: KoeSpace.s8),
          Text(p.plainRule, style: KoeType.body.copyWith(height: 1.55)),
          const SizedBox(height: KoeSpace.s16),
          Container(
            padding: const EdgeInsets.all(KoeSpace.s12),
            decoration: koeSurface(
              scheme.primary.withValues(alpha: 0.1),
              scheme.primary.withValues(alpha: 0.35),
              radius: KoeRadius.field,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.tips_and_updates_outlined,
                    size: 18, color: scheme.primary),
                const SizedBox(width: KoeSpace.s8),
                Expanded(
                  child: Text(
                    p.nativeTip,
                    style: KoeType.body.copyWith(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTileStep(
    BuildContext context,
    TileExercise tile,
    Brightness brightness,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final success = KoeColor.success(brightness);
    final danger = KoeColor.danger(brightness);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'BUILD THIS SENTENCE IN JAPANESE',
          style: KoeType.label(scheme.primary),
        ),
        const SizedBox(height: KoeSpace.s8),
        Text(
          tile.englishCue,
          style: KoeType.title.copyWith(fontSize: 20),
        ),
        const SizedBox(height: KoeSpace.s16),

        // Answer Tray
        Container(
          constraints: const BoxConstraints(minHeight: 88),
          padding: const EdgeInsets.all(KoeSpace.s16),
          decoration: koeSurface(
            scheme.surfaceContainerLow,
            _tileChecked
                ? (_tileCorrect ? success : danger)
                : scheme.outline,
            radius: KoeRadius.card,
          ),
          child: _chosenIndices.isEmpty
              ? Center(
                  child: Text(
                    'Tap the Japanese blocks below in order',
                    style: KoeType.body.copyWith(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                )
              : Wrap(
                  spacing: KoeSpace.s8,
                  runSpacing: KoeSpace.s8,
                  children: [
                    for (var i = 0; i < _chosenIndices.length; i++)
                      InputChip(
                        label: FuriganaText(
                          _bank[_chosenIndices[i]],
                          style: KoeType.body.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: _tileChecked && _tileCorrect
                            ? null
                            : () => setState(() {
                                  _chosenIndices.removeAt(i);
                                  _tileChecked = false;
                                }),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: KoeSpace.s16),

        // Tile Bank
        Wrap(
          spacing: KoeSpace.s8,
          runSpacing: KoeSpace.s8,
          children: [
            for (var i = 0; i < _bank.length; i++)
              if (!_chosenIndices.contains(i))
                ActionChip(
                  backgroundColor: scheme.surfaceContainerHighest,
                  side: BorderSide(color: scheme.outline),
                  label: FuriganaText(
                    _bank[i],
                    style: KoeType.body.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onPressed: () => setState(() {
                    _chosenIndices.add(i);
                    _tileChecked = false;
                  }),
                ),
          ],
        ),
        if (_tileChecked) ...[
          const SizedBox(height: KoeSpace.s16),
          Container(
            padding: const EdgeInsets.all(KoeSpace.s12),
            decoration: koeSurface(
              (_tileCorrect ? success : danger).withValues(alpha: 0.14),
              _tileCorrect ? success : danger,
              radius: KoeRadius.field,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _tileCorrect ? 'Natural! Say it out loud:' : 'Expected order:',
                  style: KoeType.label(_tileCorrect ? success : danger),
                ),
                const SizedBox(height: KoeSpace.s4),
                FuriganaText(
                  tile.correctTiles.join(' '),
                  style: KoeType.title.copyWith(fontSize: 18),
                ),
                const SizedBox(height: 2),
                Text(
                  tile.readingNote,
                  style: KoeType.body.copyWith(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBlankStep(
    BuildContext context,
    BlankExercise blank,
    Brightness brightness,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final success = KoeColor.success(brightness);
    final danger = KoeColor.danger(brightness);
    final picked = _blankPicked;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'FILL THE PARTICLE OR CONNECTOR',
          style: KoeType.label(scheme.primary),
        ),
        const SizedBox(height: KoeSpace.s8),
        Text(
          blank.englishCue,
          style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: KoeSpace.s12),
        Container(
          padding: const EdgeInsets.all(KoeSpace.s24),
          decoration: koeSurface(
            scheme.surfaceContainerLow,
            scheme.outline,
            radius: KoeRadius.card,
          ),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FuriganaText(
                blank.promptBefore,
                style: KoeType.title.copyWith(fontSize: 22),
              ),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: koeSurface(
                  scheme.primary.withValues(alpha: 0.14),
                  scheme.primary,
                  radius: KoeRadius.field,
                ),
                child: Text(
                  picked == null ? ' ___ ' : blank.options[picked],
                  style: KoeType.title.copyWith(
                    fontSize: 20,
                    color: scheme.primary,
                  ),
                ),
              ),
              FuriganaText(
                blank.promptAfter,
                style: KoeType.title.copyWith(fontSize: 22),
              ),
            ],
          ),
        ),
        const SizedBox(height: KoeSpace.s16),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: KoeSpace.s8,
          crossAxisSpacing: KoeSpace.s8,
          childAspectRatio: 2.5,
          children: [
            for (var i = 0; i < blank.options.length; i++)
              _BlankOption(
                text: blank.options[i],
                answered: picked != null,
                isPicked: picked == i,
                isCorrect: i == blank.correctIndex,
                success: success,
                danger: danger,
                onTap: () => setState(() => _blankPicked = i),
              ),
          ],
        ),
        if (picked != null) ...[
          const SizedBox(height: KoeSpace.s16),
          Container(
            padding: const EdgeInsets.all(KoeSpace.s12),
            decoration: koeSurface(
              scheme.surfaceContainerHighest,
              picked == blank.correctIndex ? success : danger,
              radius: KoeRadius.field,
            ),
            child: Text(
              blank.explanation,
              style: KoeType.body.copyWith(fontSize: 13),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSpeakStep(
    BuildContext context,
    GrammarPattern p,
    ColorScheme scheme,
  ) {
    return Container(
      padding: const EdgeInsets.all(KoeSpace.s24),
      decoration: koeSurface(
        scheme.surfaceContainerLow,
        scheme.primary.withValues(alpha: 0.5),
        radius: KoeRadius.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('NOW MAKE IT YOURS', style: KoeType.label(scheme.primary)),
          const SizedBox(height: KoeSpace.s12),
          Text(
            p.speakCue,
            style: KoeType.title.copyWith(fontSize: 22, height: 1.4),
          ),
          const SizedBox(height: KoeSpace.s16),
          Text(
            'Formula: ${p.formula}',
            style: KoeType.body.copyWith(
              color: scheme.onSurfaceVariant,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: KoeSpace.s8),
          Text(
            'Say one real sentence out loud at normal speed — don’t translate silently in your head.',
            style: KoeType.body.copyWith(
              color: scheme.onSurfaceVariant,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _BlankOption extends StatelessWidget {
  const _BlankOption({
    required this.text,
    required this.answered,
    required this.isPicked,
    required this.isCorrect,
    required this.success,
    required this.danger,
    required this.onTap,
  });

  final String text;
  final bool answered;
  final bool isPicked;
  final bool isCorrect;
  final Color success;
  final Color danger;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Color bg = scheme.surfaceContainerLow;
    Color border = scheme.outline;
    Color fg = scheme.onSurface;
    if (answered) {
      if (isCorrect) {
        bg = success.withValues(alpha: 0.16);
        border = success;
        fg = success;
      } else if (isPicked) {
        bg = danger.withValues(alpha: 0.16);
        border = danger;
        fg = danger;
      }
    }
    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KoeRadius.field),
        side: BorderSide(color: border, width: 1.2),
      ),
      child: InkWell(
        onTap: answered ? null : onTap,
        borderRadius: BorderRadius.circular(KoeRadius.field),
        child: Center(
          child: Text(
            text,
            style: KoeType.title.copyWith(fontSize: 17, color: fg),
          ),
        ),
      ),
    );
  }
}
